-- M1 NPC Merchant: virtual treasury buys escrowed player sell orders.
-- Closed-loop game currency only; no wallet or on-chain transfers.
begin;

create table if not exists game.npc_treasury (
  treasury_code text primary key,
  gold_balance numeric(30,8) not null check (gold_balance >= 0),
  daily_limit numeric(30,8) not null check (daily_limit >= 0),
  updated_at timestamptz not null default now()
);
insert into game.npc_treasury(treasury_code,gold_balance,daily_limit)
values ('merchant_e_01',10000,500)
on conflict (treasury_code) do nothing;

create table if not exists game.npc_market_inventory (
  treasury_code text not null references game.npc_treasury(treasury_code) on delete restrict,
  resource_code text not null references game.resource_catalog(code) on delete restrict,
  quantity numeric(30,8) not null default 0 check (quantity >= 0),
  updated_at timestamptz not null default now(),
  primary key(treasury_code,resource_code)
);

create table if not exists game.npc_market_trades (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references game.market_orders(id) on delete restrict,
  treasury_code text not null references game.npc_treasury(treasury_code),
  seller_guild_id uuid not null references game.guilds(id) on delete restrict,
  resource_code text not null references game.resource_catalog(code),
  quantity numeric(30,8) not null check(quantity > 0),
  gross_gold numeric(30,8) not null check(gross_gold > 0),
  fee_gold numeric(30,8) not null check(fee_gold >= 0),
  seller_net_gold numeric(30,8) not null check(seller_net_gold > 0),
  idempotency_key text not null unique,
  settled_at timestamptz not null default now(),
  check(gross_gold=fee_gold+seller_net_gold)
);

alter table game.npc_treasury enable row level security;
alter table game.npc_market_inventory enable row level security;
alter table game.npc_market_trades enable row level security;
revoke all on game.npc_treasury,game.npc_market_inventory,game.npc_market_trades from public,anon,authenticated;
grant select,insert on game.npc_market_trades to service_role;

create or replace function game.accept_npc_sell_order(
 p_user_id uuid,p_guild_id uuid,p_order_id uuid,p_idempotency_key text
) returns jsonb
language plpgsql security definer set search_path=''
as $fn$
declare
 v_order game.market_orders%rowtype;
 v_treasury game.npc_treasury%rowtype;
 v_trade game.npc_market_trades%rowtype;
 v_gross numeric(30,8);
 v_fee numeric(30,8);
 v_net numeric(30,8);
 v_spent_today numeric(30,8);
begin
 if p_idempotency_key is null or length(p_idempotency_key)<16 or length(p_idempotency_key)>128 then
   raise exception using errcode='22023',message='invalid_idempotency_key';
 end if;
 if not exists(select 1 from game.guilds where id=p_guild_id and owner_id=p_user_id) then
   raise exception using errcode='P0001',message='guild_not_owned';
 end if;

 select * into v_trade from game.npc_market_trades where idempotency_key=p_idempotency_key;
 if found then
   if v_trade.seller_guild_id<>p_guild_id then
     raise exception using errcode='P0001',message='idempotency_key_conflict';
   end if;
   return jsonb_build_object('replayed',true,'tradeId',v_trade.id,
    'grossGold',v_trade.gross_gold,'feeGold',v_trade.fee_gold,'sellerNetGold',v_trade.seller_net_gold);
 end if;

 select * into v_order from game.market_orders where id=p_order_id for update;
 if not found or v_order.status<>'open' or v_order.side<>'sell' or v_order.guild_id<>p_guild_id then
   raise exception using errcode='P0001',message='sell_order_unavailable';
 end if;
 select * into v_treasury from game.npc_treasury where treasury_code='merchant_e_01' for update;
 v_gross:=v_order.quantity*v_order.unit_price;
 v_fee:=round(v_gross*0.02,8);
 v_net:=v_gross-v_fee;
 select coalesce(sum(gross_gold),0) into v_spent_today
 from game.npc_market_trades
 where treasury_code=v_treasury.treasury_code and settled_at>=date_trunc('day',now());
 if v_gross>v_treasury.gold_balance or v_spent_today+v_gross>v_treasury.daily_limit then
   raise exception using errcode='P0001',message='npc_merchant_budget_exceeded';
 end if;

 update game.npc_treasury set gold_balance=gold_balance-v_gross,updated_at=now()
 where treasury_code=v_treasury.treasury_code;
 insert into game.npc_market_inventory(treasury_code,resource_code,quantity)
 values(v_treasury.treasury_code,v_order.resource_code,v_order.quantity)
 on conflict(treasury_code,resource_code) do update
 set quantity=game.npc_market_inventory.quantity+excluded.quantity,updated_at=now();
 insert into game.inventory(guild_id,resource_code,quantity)
 values(p_guild_id,'gold',v_net)
 on conflict(guild_id,resource_code) do update
 set quantity=game.inventory.quantity+excluded.quantity,updated_at=now();
 update game.market_orders set status='filled' where id=v_order.id;

 insert into game.npc_market_trades(order_id,treasury_code,seller_guild_id,resource_code,
 quantity,gross_gold,fee_gold,seller_net_gold,idempotency_key)
 values(v_order.id,v_treasury.treasury_code,p_guild_id,v_order.resource_code,
 v_order.quantity,v_gross,v_fee,v_net,p_idempotency_key)
 returning * into v_trade;

 insert into game.ledger_entries(guild_id,event_type,resource_code,delta,reference_id,idempotency_key,metadata)
 values
 (p_guild_id,'npc_market_sale','gold',v_net,v_trade.id,'npc-sale-gold:'||v_trade.id::text,
  jsonb_build_object('npc',v_treasury.treasury_code,'gross',v_gross,'fee',v_fee)),
 (p_guild_id,'npc_market_fee','gold',-v_fee,v_trade.id,'npc-sale-fee:'||v_trade.id::text,
  jsonb_build_object('feeRate',0.02,'npc',v_treasury.treasury_code));
 insert into game.economy_ledger_entries(event_type,resource_code,delta,reference_id,idempotency_key,metadata)
 values('npc_market_fee','gold',v_fee,v_trade.id,'npc-fee:'||v_trade.id::text,
 jsonb_build_object('treasury',v_treasury.treasury_code,'feeRate',0.02));

 return jsonb_build_object('replayed',false,'tradeId',v_trade.id,'orderId',v_order.id,
 'resourceCode',v_order.resource_code,'quantity',v_order.quantity,
 'grossGold',v_gross,'feeGold',v_fee,'sellerNetGold',v_net,
 'treasuryBalance',v_treasury.gold_balance-v_gross);
end;
$fn$;

revoke all on function game.accept_npc_sell_order(uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function game.accept_npc_sell_order(uuid,uuid,uuid,text) to service_role;
commit;
