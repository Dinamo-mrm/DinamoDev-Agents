-- Swarm Mining M1 economy: escrowed sell orders and atomic trade settlement.
-- Game economy is closed-loop and virtual. No token or real-money payout is created here.
begin;

create table if not exists game.market_trades (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references game.market_orders(id) on delete restrict,
  seller_guild_id uuid not null references game.guilds(id) on delete restrict,
  buyer_guild_id uuid not null references game.guilds(id) on delete restrict,
  resource_code text not null references game.resource_catalog(code) on delete restrict,
  quantity numeric(30,8) not null check (quantity > 0),
  gross_gold numeric(30,8) not null check (gross_gold > 0),
  fee_gold numeric(30,8) not null check (fee_gold >= 0),
  seller_net_gold numeric(30,8) not null check (seller_net_gold > 0),
  idempotency_key text not null unique,
  settled_at timestamptz not null default now(),
  check (seller_guild_id <> buyer_guild_id),
  check (gross_gold = fee_gold + seller_net_gold)
);

create index if not exists idx_game_trades_seller on game.market_trades(seller_guild_id, settled_at desc);
create index if not exists idx_game_trades_buyer on game.market_trades(buyer_guild_id, settled_at desc);

create table if not exists game.economy_ledger_entries (
  id uuid primary key default gen_random_uuid(),
  event_type text not null,
  resource_code text not null references game.resource_catalog(code) on delete restrict,
  delta numeric(30,8) not null check (delta <> 0),
  reference_id uuid,
  idempotency_key text not null unique,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table game.economy_ledger_entries enable row level security;
revoke all on game.economy_ledger_entries from public, anon, authenticated;
grant select, insert on game.economy_ledger_entries to service_role;

alter table game.market_trades enable row level security;
create policy "guild participants read own trades"
  on game.market_trades for select to authenticated
  using (
    exists (select 1 from game.guilds g where g.id = seller_guild_id and g.owner_id = (select auth.uid()))
    or exists (select 1 from game.guilds g where g.id = buyer_guild_id and g.owner_id = (select auth.uid()))
  );

-- Starter treasury: 100 virtual gold per new guild, recorded in the append-only ledger.
create or replace function game.create_guild_with_starter_agents(
  p_user_id uuid,
  p_name text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_guild game.guilds%rowtype;
  v_agents jsonb;
begin
  if p_user_id is null or p_name is null or length(trim(p_name)) < 3 or length(trim(p_name)) > 40 then
    raise exception using errcode = '22023', message = 'invalid_guild_input';
  end if;

  insert into game.guilds(owner_id, name)
  values (p_user_id, trim(p_name))
  returning * into v_guild;

  insert into game.agent_units(guild_id, agent_code, role, rank, status)
  values
    (v_guild.id, 'scout-01', 'scout', 'E', 'idle'),
    (v_guild.id, 'miner-01', 'miner', 'E', 'idle'),
    (v_guild.id, 'alchemist-01', 'alchemist', 'E', 'idle'),
    (v_guild.id, 'guardian-01', 'guardian', 'E', 'idle'),
    (v_guild.id, 'merchant-01', 'merchant', 'E', 'idle'),
    (v_guild.id, 'qa-01', 'qa', 'E', 'idle');

  insert into game.inventory(guild_id, resource_code, quantity)
  values (v_guild.id, 'gold', 100);

  insert into game.ledger_entries(guild_id, event_type, resource_code, delta, idempotency_key, metadata)
  values (v_guild.id, 'starter_grant', 'gold', 100,
    'starter-gold:' || v_guild.id::text,
    jsonb_build_object('reason', 'M1 guild onboarding grant'));

  select jsonb_agg(jsonb_build_object(
    'id', a.id, 'agentCode', a.agent_code, 'role', a.role,
    'rank', a.rank, 'status', a.status
  ) order by a.agent_code)
  into v_agents
  from game.agent_units a
  where a.guild_id = v_guild.id;

  return jsonb_build_object(
    'guild', jsonb_build_object(
      'id', v_guild.id, 'name', v_guild.name,
      'rank', v_guild.rank, 'createdAt', v_guild.created_at
    ),
    'agents', coalesce(v_agents, '[]'::jsonb),
    'startingGold', 100
  );
end;
$$;

create or replace function game.create_sell_order(
  p_user_id uuid,
  p_guild_id uuid,
  p_resource_code text,
  p_quantity numeric,
  p_unit_price numeric,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_stock numeric(30,8);
  v_order game.market_orders%rowtype;
  v_existing game.ledger_entries%rowtype;
begin
  if p_idempotency_key is null or length(p_idempotency_key) < 16 or length(p_idempotency_key) > 128
     or p_quantity is null or p_quantity <= 0 or p_unit_price is null or p_unit_price <= 0 then
    raise exception using errcode = '22023', message = 'invalid_order_input';
  end if;
  if not exists (select 1 from game.guilds g where g.id = p_guild_id and g.owner_id = p_user_id) then
    raise exception using errcode = 'P0001', message = 'guild_not_owned';
  end if;

  select * into v_existing from game.ledger_entries
    where idempotency_key = 'order-escrow:' || p_idempotency_key;
  if found then
    if v_existing.guild_id <> p_guild_id or v_existing.event_type <> 'market_escrow' then
      raise exception using errcode = 'P0001', message = 'idempotency_key_conflict';
    end if;
    select * into v_order from game.market_orders where id = v_existing.reference_id;
    return jsonb_build_object('replayed', true, 'orderId', v_order.id,
      'status', v_order.status, 'resourceCode', v_order.resource_code,
      'quantity', v_order.quantity, 'unitPrice', v_order.unit_price);
  end if;

  if not exists (select 1 from game.resource_catalog r where r.code = p_resource_code and r.tradable and r.resource_type <> 'currency') then
    raise exception using errcode = 'P0001', message = 'resource_not_tradable';
  end if;

  perform 1 from game.inventory i
    where i.guild_id = p_guild_id and i.resource_code = p_resource_code
    for update;
  select i.quantity into v_stock from game.inventory i
    where i.guild_id = p_guild_id and i.resource_code = p_resource_code;
  if coalesce(v_stock, 0) < p_quantity then
    raise exception using errcode = 'P0001', message = 'insufficient_resource';
  end if;

  update game.inventory set quantity = quantity - p_quantity, updated_at = now()
    where guild_id = p_guild_id and resource_code = p_resource_code;

  insert into game.market_orders(guild_id, resource_code, side, quantity, unit_price, status)
    values (p_guild_id, p_resource_code, 'sell', p_quantity, p_unit_price, 'open')
    returning * into v_order;

  insert into game.ledger_entries(guild_id, event_type, resource_code, delta, reference_id, idempotency_key, metadata)
    values (p_guild_id, 'market_escrow', p_resource_code, -p_quantity, v_order.id,
      'order-escrow:' || p_idempotency_key,
      jsonb_build_object('side', 'sell', 'quantity', p_quantity));

  return jsonb_build_object('replayed', false, 'orderId', v_order.id, 'status', v_order.status,
    'resourceCode', v_order.resource_code, 'quantity', v_order.quantity,
    'unitPrice', v_order.unit_price);
end;
$$;

create or replace function game.accept_sell_order(
  p_user_id uuid,
  p_buyer_guild_id uuid,
  p_order_id uuid,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order game.market_orders%rowtype;
  v_trade game.market_trades%rowtype;
  v_buyer_gold numeric(30,8);
  v_gross numeric(30,8);
  v_fee numeric(30,8);
  v_net numeric(30,8);
begin
  if p_idempotency_key is null or length(p_idempotency_key) < 16 or length(p_idempotency_key) > 128 then
    raise exception using errcode = '22023', message = 'invalid_idempotency_key';
  end if;
  if not exists (select 1 from game.guilds g where g.id = p_buyer_guild_id and g.owner_id = p_user_id) then
    raise exception using errcode = 'P0001', message = 'guild_not_owned';
  end if;

  select * into v_trade from game.market_trades where idempotency_key = p_idempotency_key;
  if found then
    if v_trade.buyer_guild_id <> p_buyer_guild_id then
      raise exception using errcode = 'P0001', message = 'idempotency_key_conflict';
    end if;
    return jsonb_build_object('replayed', true, 'tradeId', v_trade.id,
      'grossGold', v_trade.gross_gold, 'feeGold', v_trade.fee_gold,
      'sellerNetGold', v_trade.seller_net_gold);
  end if;

  select * into v_order from game.market_orders where id = p_order_id for update;
  if not found or v_order.status <> 'open' or v_order.side <> 'sell' then
    raise exception using errcode = 'P0001', message = 'order_unavailable';
  end if;
  if v_order.guild_id = p_buyer_guild_id then
    raise exception using errcode = 'P0001', message = 'self_trade_not_allowed';
  end if;

  perform 1 from game.inventory i
    where i.guild_id = p_buyer_guild_id and i.resource_code = 'gold'
    for update;
  select i.quantity into v_buyer_gold from game.inventory i
    where i.guild_id = p_buyer_guild_id and i.resource_code = 'gold';

  v_gross := v_order.quantity * v_order.unit_price;
  v_fee := round(v_gross * 0.02, 8);
  v_net := v_gross - v_fee;
  if coalesce(v_buyer_gold, 0) < v_gross then
    raise exception using errcode = 'P0001', message = 'insufficient_gold';
  end if;

  update game.inventory set quantity = quantity - v_gross, updated_at = now()
    where guild_id = p_buyer_guild_id and resource_code = 'gold';
  insert into game.inventory(guild_id, resource_code, quantity)
    values (v_order.guild_id, 'gold', v_net)
    on conflict (guild_id, resource_code)
    do update set quantity = game.inventory.quantity + excluded.quantity, updated_at = now();
  insert into game.inventory(guild_id, resource_code, quantity)
    values (p_buyer_guild_id, v_order.resource_code, v_order.quantity)
    on conflict (guild_id, resource_code)
    do update set quantity = game.inventory.quantity + excluded.quantity, updated_at = now();

  update game.market_orders set status = 'filled' where id = v_order.id;

  insert into game.market_trades(order_id, seller_guild_id, buyer_guild_id, resource_code,
    quantity, gross_gold, fee_gold, seller_net_gold, idempotency_key)
  values (v_order.id, v_order.guild_id, p_buyer_guild_id, v_order.resource_code,
    v_order.quantity, v_gross, v_fee, v_net, p_idempotency_key)
  returning * into v_trade;

  insert into game.ledger_entries(guild_id, event_type, resource_code, delta, reference_id, idempotency_key, metadata)
  values
    (p_buyer_guild_id, 'market_purchase', 'gold', -v_gross, v_trade.id, 'trade-buyer-gold:' || v_trade.id::text, '{}'::jsonb),
    (v_order.guild_id, 'market_sale', 'gold', v_net, v_trade.id, 'trade-seller-gold:' || v_trade.id::text, '{}'::jsonb),
    (p_buyer_guild_id, 'market_purchase', v_order.resource_code, v_order.quantity, v_trade.id, 'trade-buyer-resource:' || v_trade.id::text, '{}'::jsonb);

  insert into game.economy_ledger_entries(event_type, resource_code, delta, reference_id, idempotency_key, metadata)
  values ('market_fee', 'gold', v_fee, v_trade.id, 'trade-fee:' || v_trade.id::text,
    jsonb_build_object('feeRate', 0.02, 'sellerGuildId', v_order.guild_id));

  return jsonb_build_object('replayed', false, 'tradeId', v_trade.id,
    'grossGold', v_gross, 'feeGold', v_fee, 'sellerNetGold', v_net,
    'resourceCode', v_order.resource_code, 'quantity', v_order.quantity);
end;
$$;

revoke all on function game.create_guild_with_starter_agents(uuid, text) from public, anon, authenticated;
revoke all on function game.create_sell_order(uuid, uuid, text, numeric, numeric, text) from public, anon, authenticated;
revoke all on function game.accept_sell_order(uuid, uuid, uuid, text) from public, anon, authenticated;
grant execute on function game.create_guild_with_starter_agents(uuid, text) to service_role;
grant execute on function game.create_sell_order(uuid, uuid, text, numeric, numeric, text) to service_role;
grant execute on function game.accept_sell_order(uuid, uuid, uuid, text) to service_role;

grant select, insert on game.market_trades to service_role;
grant select, insert, update on game.market_orders to service_role;
grant select, insert, update on game.inventory to service_role;
grant select, insert on game.ledger_entries to service_role;

commit;
