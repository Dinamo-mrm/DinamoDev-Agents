-- DinamoDev Swarm Mining M1: server-authoritative dungeon expeditions.
-- Virtual economy only. No wallet, token, or on-chain transfers.
begin;

create table if not exists game.dungeon_expeditions (
  id uuid primary key default gen_random_uuid(),
  guild_id uuid not null references game.guilds(id) on delete restrict,
  dungeon_code text not null,
  dungeon_rank text not null check (dungeon_rank in ('E','D','C','B','A','S')),
  party_agent_ids uuid[] not null check (cardinality(party_agent_ids) between 1 and 4),
  status text not null default 'active' check (status in ('active','succeeded','failed','abandoned')),
  energy_cost numeric(30,8) not null check (energy_cost > 0),
  started_at timestamptz not null default now(),
  resolves_at timestamptz not null,
  resolved_at timestamptz,
  success_roll numeric(8,7),
  reward_resource_code text references game.resource_catalog(code),
  reward_quantity numeric(30,8) not null default 0 check (reward_quantity >= 0),
  idempotency_key text not null unique,
  created_at timestamptz not null default now(),
  check (resolves_at > started_at)
);
create index if not exists idx_dungeon_expeditions_guild
  on game.dungeon_expeditions(guild_id,created_at desc);
create index if not exists idx_dungeon_expeditions_active
  on game.dungeon_expeditions(status,resolves_at);

create table if not exists game.dungeon_encounters (
  id uuid primary key default gen_random_uuid(),
  expedition_id uuid not null references game.dungeon_expeditions(id) on delete restrict,
  encounter_no smallint not null check (encounter_no between 1 and 10),
  enemy_code text not null,
  enemy_rank text not null check (enemy_rank in ('E','D','C','B','A','S')),
  threat_score integer not null check (threat_score between 1 and 1000),
  defeated boolean not null default false,
  created_at timestamptz not null default now(),
  unique(expedition_id,encounter_no)
);

alter table game.dungeon_expeditions enable row level security;
alter table game.dungeon_encounters enable row level security;
revoke all on game.dungeon_expeditions,game.dungeon_encounters from public,anon,authenticated;

create or replace function game.start_dungeon_expedition(
 p_user_id uuid,p_guild_id uuid,p_dungeon_code text,p_dungeon_rank text,
 p_agent_ids uuid[],p_idempotency_key text
) returns jsonb
language plpgsql security definer set search_path=''
as $fn$
declare
 v_guild game.guilds%rowtype;
 v_energy numeric(30,8);
 v_cost numeric(30,8);
 v_exp game.dungeon_expeditions%rowtype;
 v_agent_count integer;
 v_rank_power integer;
begin
 if p_idempotency_key is null or length(p_idempotency_key)<16 or length(p_idempotency_key)>128
    or p_dungeon_code !~ '^[a-z0-9_]{3,40}$'
    or p_dungeon_rank not in ('E','D','C','B','A','S')
    or cardinality(p_agent_ids) not between 1 and 4 then
   raise exception using errcode='22023',message='invalid_dungeon_expedition_payload';
 end if;
 select * into v_exp from game.dungeon_expeditions where idempotency_key=p_idempotency_key;
 if found then
   if v_exp.guild_id<>p_guild_id then raise exception using errcode='P0001',message='idempotency_key_conflict'; end if;
   return jsonb_build_object('replayed',true,'expeditionId',v_exp.id,'status',v_exp.status,'resolvesAt',v_exp.resolves_at);
 end if;
 select * into v_guild from game.guilds where id=p_guild_id and owner_id=p_user_id for update;
 if not found then raise exception using errcode='P0001',message='guild_not_owned'; end if;
 if array_length(p_agent_ids,1)<>(select count(distinct x) from unnest(p_agent_ids) x) then
   raise exception using errcode='22023',message='duplicate_party_agent';
 end if;
 perform 1 from game.agent_units
 where guild_id=p_guild_id and id=any(p_agent_ids) and status='idle'
 for update;
 select count(*) into v_agent_count from game.agent_units
 where guild_id=p_guild_id and id=any(p_agent_ids) and status='idle';
 if v_agent_count<>cardinality(p_agent_ids) then
   raise exception using errcode='P0001',message='party_agents_unavailable';
 end if;
 v_cost:=cardinality(p_agent_ids)*5;
 select quantity into v_energy from game.inventory
 where guild_id=p_guild_id and resource_code='energy' for update;
 if coalesce(v_energy,0)<v_cost then raise exception using errcode='P0001',message='insufficient_energy'; end if;
 update game.inventory set quantity=quantity-v_cost,updated_at=now()
 where guild_id=p_guild_id and resource_code='energy';
 update game.agent_units set status='working' where guild_id=p_guild_id and id=any(p_agent_ids);
 insert into game.dungeon_expeditions(guild_id,dungeon_code,dungeon_rank,party_agent_ids,energy_cost,resolves_at,idempotency_key)
 values(p_guild_id,p_dungeon_code,p_dungeon_rank,p_agent_ids,v_cost,now()+interval '60 seconds',p_idempotency_key)
 returning * into v_exp;
 v_rank_power:=case p_dungeon_rank when 'E' then 1 when 'D' then 2 when 'C' then 3 when 'B' then 4 when 'A' then 5 else 6 end;
 insert into game.dungeon_encounters(expedition_id,encounter_no,enemy_code,enemy_rank,threat_score)
 values(v_exp.id,1,'dungeon_guardian_'||lower(p_dungeon_rank),p_dungeon_rank,10*v_rank_power);
 insert into game.ledger_entries(guild_id,event_type,resource_code,delta,reference_id,idempotency_key,metadata)
 values(p_guild_id,'dungeon_energy_cost','energy',-v_cost,v_exp.id,'dungeon-energy:'||v_exp.id::text,
 jsonb_build_object('dungeonCode',p_dungeon_code,'rank',p_dungeon_rank,'partySize',cardinality(p_agent_ids)));
 return jsonb_build_object('replayed',false,'expeditionId',v_exp.id,'status',v_exp.status,
 'energyCost',v_cost,'resolvesAt',v_exp.resolves_at);
end;
$fn$;

create or replace function game.resolve_dungeon_expedition(p_expedition_id uuid)
returns jsonb
language plpgsql security definer set search_path=''
as $fn$
declare
 v_exp game.dungeon_expeditions%rowtype;
 v_power numeric;
 v_rank_power integer;
 v_roll numeric;
 v_success boolean;
 v_reward numeric;
 v_resource text;
begin
 select * into v_exp from game.dungeon_expeditions where id=p_expedition_id for update;
 if not found then raise exception using errcode='P0002',message='expedition_not_found'; end if;
 if v_exp.status<>'active' then
   return jsonb_build_object('replayed',true,'expeditionId',v_exp.id,'status',v_exp.status,
     'rewardResourceCode',v_exp.reward_resource_code,'rewardQuantity',v_exp.reward_quantity);
 end if;
 if now()<v_exp.resolves_at then raise exception using errcode='P0001',message='expedition_not_ready'; end if;
 v_rank_power:=case v_exp.dungeon_rank when 'E' then 1 when 'D' then 2 when 'C' then 3 when 'B' then 4 when 'A' then 5 else 6 end;
 select coalesce(sum(case rank when 'E' then 1 when 'D' then 2 when 'C' then 3 when 'B' then 4 when 'A' then 5 else 6 end),0)
 into v_power from game.agent_units where id=any(v_exp.party_agent_ids) and guild_id=v_exp.guild_id;
 v_roll:=random();
 v_success:=v_roll<least(0.95,greatest(0.10,0.55+(v_power-cardinality(v_exp.party_agent_ids)*v_rank_power)*0.05));
 v_resource:=case when v_exp.dungeon_rank in ('A','S') then 'crystal' else 'iron' end;
 v_reward:=case when v_success then (v_rank_power*2+cardinality(v_exp.party_agent_ids))::numeric else 0 end;
 update game.dungeon_expeditions set status=case when v_success then 'succeeded' else 'failed' end,
 success_roll=v_roll,resolved_at=now(),reward_resource_code=case when v_success then v_resource else null end,
 reward_quantity=v_reward where id=v_exp.id;
 update game.agent_units set status='idle' where id=any(v_exp.party_agent_ids) and guild_id=v_exp.guild_id and status='working';
 if v_success then
   insert into game.inventory(guild_id,resource_code,quantity)
   values(v_exp.guild_id,v_resource,v_reward)
   on conflict(guild_id,resource_code) do update
   set quantity=game.inventory.quantity+excluded.quantity,updated_at=now();
   insert into game.ledger_entries(guild_id,event_type,resource_code,delta,reference_id,idempotency_key,metadata)
   values(v_exp.guild_id,'dungeon_reward',v_resource,v_reward,v_exp.id,'dungeon-reward:'||v_exp.id::text,
    jsonb_build_object('rank',v_exp.dungeon_rank,'roll',v_roll,'partySize',cardinality(v_exp.party_agent_ids)));
 end if;
 update game.dungeon_encounters set defeated=v_success where expedition_id=v_exp.id;
 return jsonb_build_object('replayed',false,'expeditionId',v_exp.id,
  'status',case when v_success then 'succeeded' else 'failed' end,
  'rewardResourceCode',case when v_success then v_resource else null end,
  'rewardQuantity',v_reward,'successRoll',v_roll);
end;
$fn$;

revoke all on function game.start_dungeon_expedition(uuid,uuid,text,text,uuid[],text) from public,anon,authenticated;
revoke all on function game.resolve_dungeon_expedition(uuid) from public,anon,authenticated;
grant execute on function game.start_dungeon_expedition(uuid,uuid,text,text,uuid[],text) to service_role;
grant execute on function game.resolve_dungeon_expedition(uuid) to service_role;
commit;
