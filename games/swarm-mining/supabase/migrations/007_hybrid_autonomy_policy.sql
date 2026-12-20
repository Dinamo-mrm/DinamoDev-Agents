-- M1 hybrid autonomy policy and durable task queue.
begin;

create table if not exists game.guild_autonomy_settings (
  guild_id uuid primary key references game.guilds(id) on delete cascade,
  autonomy_mode text not null default 'hybrid' check (autonomy_mode in ('manual','hybrid','autonomous')),
  risk_policy text not null default 'balanced' check (risk_policy in ('conservative','balanced','aggressive')),
  max_concurrent_tasks integer not null default 3 check (max_concurrent_tasks between 1 and 3),
  max_task_gold numeric(20,8) not null default 10 check (max_task_gold between 0 and 10),
  daily_gold_budget numeric(20,8) not null default 20 check (daily_gold_budget between 0 and 20),
  daily_energy_budget numeric(20,8) not null default 30 check (daily_energy_budget between 0 and 30),
  max_offline_hours integer not null default 8 check (max_offline_hours between 0 and 8),
  allow_market_orders boolean not null default false,
  allow_external_actions boolean not null default false,
  updated_at timestamptz not null default now()
);

create table if not exists game.agent_tasks (
  id uuid primary key default gen_random_uuid(),
  guild_id uuid not null references game.guilds(id) on delete cascade,
  agent_unit_id uuid references game.agent_units(id) on delete set null,
  task_type text not null check (task_type in ('explore','excavate','refine','craft','deliver','quality_check')),
  status text not null default 'queued' check (status in ('queued','running','paused','completed','failed','cancelled')),
  priority smallint not null default 50 check (priority between 1 and 100),
  objective jsonb not null default '{}'::jsonb,
  resource_budget jsonb not null default '{}'::jsonb,
  result jsonb,
  idempotency_key text not null unique,
  requested_by uuid not null references auth.users(id) on delete restrict,
  started_at timestamptz,
  finished_at timestamptz,
  created_at timestamptz not null default now(),
  check (finished_at is null or started_at is null or finished_at >= started_at)
);

create table if not exists game.guild_daily_task_usage (
  guild_id uuid not null references game.guilds(id) on delete cascade,
  usage_date date not null,
  reserved_gold numeric(20,8) not null default 0 check (reserved_gold >= 0),
  reserved_energy numeric(20,8) not null default 0 check (reserved_energy >= 0),
  updated_at timestamptz not null default now(),
  primary key (guild_id, usage_date)
);

create index if not exists idx_agent_tasks_dispatch on game.agent_tasks(status, priority desc, created_at) where status in ('queued','paused');
create index if not exists idx_agent_tasks_guild_created on game.agent_tasks(guild_id, created_at desc);

alter table game.guild_autonomy_settings enable row level security;
alter table game.agent_tasks enable row level security;
alter table game.guild_daily_task_usage enable row level security;

drop policy if exists "guild owners read autonomy settings" on game.guild_autonomy_settings;
create policy "guild owners read autonomy settings" on game.guild_autonomy_settings for select to authenticated using (exists (select 1 from game.guilds g where g.id = guild_id and g.owner_id = (select auth.uid())));
drop policy if exists "guild owners read own agent tasks" on game.agent_tasks;
create policy "guild owners read own agent tasks" on game.agent_tasks for select to authenticated using (exists (select 1 from game.guilds g where g.id = guild_id and g.owner_id = (select auth.uid())));
drop policy if exists "guild owners read daily task usage" on game.guild_daily_task_usage;
create policy "guild owners read daily task usage" on game.guild_daily_task_usage for select to authenticated using (exists (select 1 from game.guilds g where g.id = guild_id and g.owner_id = (select auth.uid())));

revoke all on game.guild_autonomy_settings, game.agent_tasks, game.guild_daily_task_usage from public, anon, authenticated;
grant select, insert, update on game.guild_autonomy_settings, game.agent_tasks, game.guild_daily_task_usage to service_role;

create or replace function game.apply_default_guild_autonomy_policy() returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  insert into game.guild_autonomy_settings(guild_id, autonomy_mode, risk_policy) values (new.id, 'hybrid', 'balanced') on conflict (guild_id) do nothing;
  return new;
end;
$fn$;
drop trigger if exists trg_guild_default_autonomy_policy on game.guilds;
create trigger trg_guild_default_autonomy_policy after insert on game.guilds for each row execute function game.apply_default_guild_autonomy_policy();

create or replace function game.create_agent_task(p_user_id uuid, p_guild_id uuid, p_task_type text, p_objective jsonb, p_resource_budget jsonb, p_priority smallint, p_idempotency_key text) returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare v_policy game.guild_autonomy_settings%rowtype; v_existing game.agent_tasks%rowtype; v_gold numeric(20,8); v_energy numeric(20,8); v_task game.agent_tasks%rowtype; v_active integer;
begin
  if p_idempotency_key is null or length(p_idempotency_key) < 16 or length(p_idempotency_key) > 128 then raise exception using errcode='22023', message='invalid_idempotency_key'; end if;
  if p_task_type not in ('explore','excavate','refine','craft','deliver','quality_check') then raise exception using errcode='22023', message='invalid_task_type'; end if;
  if jsonb_typeof(coalesce(p_objective, '{}'::jsonb)) <> 'object' or jsonb_typeof(coalesce(p_resource_budget, '{}'::jsonb)) <> 'object' then raise exception using errcode='22023', message='invalid_task_payload'; end if;
  if not exists(select 1 from game.guilds g where g.id=p_guild_id and g.owner_id=p_user_id) then raise exception using errcode='P0001', message='guild_not_owned'; end if;
  select * into v_existing from game.agent_tasks where idempotency_key=p_idempotency_key;
  if found then if v_existing.guild_id <> p_guild_id or v_existing.requested_by <> p_user_id then raise exception using errcode='P0001', message='idempotency_key_conflict'; end if; return jsonb_build_object('replayed',true,'task',to_jsonb(v_existing)); end if;
  select * into v_policy from game.guild_autonomy_settings where guild_id=p_guild_id for update;
  if not found then raise exception using errcode='P0001', message='autonomy_policy_missing'; end if;
  if v_policy.autonomy_mode <> 'hybrid' then raise exception using errcode='P0001', message='hybrid_autonomy_required'; end if;
  v_gold := coalesce((p_resource_budget->>'gold')::numeric,0); v_energy := coalesce((p_resource_budget->>'energy')::numeric,0);
  if v_gold < 0 or v_energy < 0 or v_gold > v_policy.max_task_gold then raise exception using errcode='P0001', message='task_budget_exceeded'; end if;
  select count(*) into v_active from game.agent_tasks where guild_id=p_guild_id and status in ('queued','running');
  if v_active >= v_policy.max_concurrent_tasks then raise exception using errcode='P0001', message='concurrent_task_limit'; end if;
  insert into game.guild_daily_task_usage(guild_id,usage_date) values(p_guild_id,(now() at time zone 'utc')::date) on conflict do nothing;
  perform 1 from game.guild_daily_task_usage where guild_id=p_guild_id and usage_date=(now() at time zone 'utc')::date for update;
  if (select reserved_gold + v_gold from game.guild_daily_task_usage where guild_id=p_guild_id and usage_date=(now() at time zone 'utc')::date) > v_policy.daily_gold_budget then raise exception using errcode='P0001', message='daily_gold_budget_exceeded'; end if;
  if (select reserved_energy + v_energy from game.guild_daily_task_usage where guild_id=p_guild_id and usage_date=(now() at time zone 'utc')::date) > v_policy.daily_energy_budget then raise exception using errcode='P0001', message='daily_energy_budget_exceeded'; end if;
  update game.guild_daily_task_usage set reserved_gold=reserved_gold+v_gold,reserved_energy=reserved_energy+v_energy,updated_at=now() where guild_id=p_guild_id and usage_date=(now() at time zone 'utc')::date;
  insert into game.agent_tasks(guild_id,task_type,priority,objective,resource_budget,idempotency_key,requested_by) values(p_guild_id,p_task_type,coalesce(p_priority,50),coalesce(p_objective,'{}'::jsonb),coalesce(p_resource_budget,'{}'::jsonb),p_idempotency_key,p_user_id) returning * into v_task;
  return jsonb_build_object('replayed',false,'task',to_jsonb(v_task));
end;
$fn$;

create or replace function game.claim_next_agent_task(p_worker_id text) returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare v_task game.agent_tasks%rowtype; v_policy game.guild_autonomy_settings%rowtype; v_agent game.agent_units%rowtype; v_active integer; v_required_role text;
begin
  if p_worker_id is null or length(trim(p_worker_id)) < 3 or length(p_worker_id) > 100 then raise exception using errcode='22023', message='invalid_worker_id'; end if;
  select t.* into v_task from game.agent_tasks t join game.guild_autonomy_settings s on s.guild_id=t.guild_id
    where t.status='queued' and s.autonomy_mode='hybrid'
      and t.created_at >= now() - make_interval(hours => s.max_offline_hours)
    order by t.priority desc,t.created_at limit 1 for update of t skip locked;
  if not found then return jsonb_build_object('claimed',false); end if;
  select * into v_policy from game.guild_autonomy_settings where guild_id=v_task.guild_id for update;
  select count(*) into v_active from game.agent_tasks where guild_id=v_task.guild_id and status='running';
  if v_active >= v_policy.max_concurrent_tasks then return jsonb_build_object('claimed',false,'reason','concurrency_limit'); end if;
  v_required_role := case v_task.task_type when 'explore' then 'scout' when 'excavate' then 'miner' when 'refine' then 'alchemist' when 'craft' then 'alchemist' when 'deliver' then 'merchant' when 'quality_check' then 'qa' end;
  select * into v_agent from game.agent_units where guild_id=v_task.guild_id and role=v_required_role and status='idle' order by agent_code limit 1 for update skip locked;
  if not found then return jsonb_build_object('claimed',false,'reason','no_available_agent'); end if;
  update game.agent_units set status='working' where id=v_agent.id;
  update game.agent_tasks set status='running',agent_unit_id=v_agent.id,started_at=coalesce(started_at,now()) where id=v_task.id returning * into v_task;
  return jsonb_build_object('claimed',true,'task',to_jsonb(v_task),'agent',jsonb_build_object('id',v_agent.id,'agentCode',v_agent.agent_code,'role',v_agent.role),'workerId',p_worker_id);
end;
$fn$;

create or replace function game.finish_agent_task(p_task_id uuid,p_success boolean,p_result jsonb default '{}'::jsonb) returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare v_task game.agent_tasks%rowtype;
begin
  select * into v_task from game.agent_tasks where id=p_task_id and status='running' for update;
  if not found then raise exception using errcode='P0001',message='running_task_not_found'; end if;
  update game.agent_tasks set status=case when p_success then 'completed' else 'failed' end,result=coalesce(p_result,'{}'::jsonb),finished_at=now() where id=p_task_id returning * into v_task;
  if v_task.agent_unit_id is not null then update game.agent_units set status='idle' where id=v_task.agent_unit_id and status='working'; end if;
  return to_jsonb(v_task);
end;
$fn$;
create or replace function game.set_agent_task_status(p_user_id uuid,p_guild_id uuid,p_task_id uuid,p_status text) returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare v_task game.agent_tasks%rowtype;
begin
  if p_status not in ('queued','paused','cancelled') then raise exception using errcode='22023',message='invalid_player_task_status'; end if;
  if not exists(select 1 from game.guilds where id=p_guild_id and owner_id=p_user_id) then raise exception using errcode='P0001',message='guild_not_owned'; end if;
  update game.agent_tasks set status=p_status,finished_at=case when p_status='cancelled' then now() else finished_at end where id=p_task_id and guild_id=p_guild_id and status in ('queued','running','paused') returning * into v_task;
  if not found then raise exception using errcode='P0001',message='task_not_available'; end if;
  if p_status in ('paused','cancelled') and v_task.agent_unit_id is not null then
    update game.agent_units set status='idle' where id=v_task.agent_unit_id and status='working';
  end if;
  if p_status='queued' then
    update game.agent_tasks set agent_unit_id=null,finished_at=null where id=v_task.id returning * into v_task;
  end if;
  return to_jsonb(v_task);
end;
$fn$;

revoke all on function game.apply_default_guild_autonomy_policy() from public,anon,authenticated;
revoke all on function game.create_agent_task(uuid,uuid,text,jsonb,jsonb,smallint,text) from public,anon,authenticated;
revoke all on function game.claim_next_agent_task(text) from public,anon,authenticated;
revoke all on function game.finish_agent_task(uuid,boolean,jsonb) from public,anon,authenticated;
revoke all on function game.set_agent_task_status(uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function game.apply_default_guild_autonomy_policy() to service_role;
grant execute on function game.create_agent_task(uuid,uuid,text,jsonb,jsonb,smallint,text) to service_role;
grant execute on function game.claim_next_agent_task(text) to service_role;
grant execute on function game.finish_agent_task(uuid,boolean,jsonb) to service_role;
grant execute on function game.set_agent_task_status(uuid,uuid,uuid,text) to service_role;

insert into game.guild_autonomy_settings(guild_id,autonomy_mode,risk_policy) select id,'hybrid','balanced' from game.guilds on conflict(guild_id) do nothing;
commit;