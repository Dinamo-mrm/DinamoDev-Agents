-- M1 hybrid autonomy policy. Defaults are conservative and server-enforced.
begin;

create table if not exists game.guild_autonomy_settings (
  guild_id uuid primary key references game.guilds(id) on delete cascade,
  autonomy_mode text not null default 'hybrid'
    check (autonomy_mode in ('manual','hybrid','autonomous')),
  risk_policy text not null default 'balanced'
    check (risk_policy in ('conservative','balanced','aggressive')),
  max_concurrent_tasks integer not null default 3
    check (max_concurrent_tasks between 1 and 3),
  max_task_gold numeric(20,8) not null default 10
    check (max_task_gold >= 0 and max_task_gold <= 10),
  daily_gold_budget numeric(20,8) not null default 20
    check (daily_gold_budget >= 0 and daily_gold_budget <= 20),
  daily_energy_budget numeric(20,8) not null default 30
    check (daily_energy_budget >= 0 and daily_energy_budget <= 30),
  max_offline_hours integer not null default 8
    check (max_offline_hours between 0 and 8),
  allow_market_orders boolean not null default false,
  allow_external_actions boolean not null default false,
  updated_at timestamptz not null default now()
);

create table if not exists game.agent_tasks (
  id uuid primary key default gen_random_uuid(),
  guild_id uuid not null references game.guilds(id) on delete cascade,
  agent_unit_id uuid references game.agent_units(id) on delete set null,
  task_type text not null check (task_type in ('explore','excavate','refine','craft','deliver','quality_check')),
  status text not null default 'queued'
    check (status in ('queued','running','paused','completed','failed','cancelled')),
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

create index if not exists idx_agent_tasks_dispatch
  on game.agent_tasks(status, priority desc, created_at)
  where status in ('queued','paused');
create index if not exists idx_agent_tasks_guild_created
  on game.agent_tasks(guild_id, created_at desc);

alter table game.guild_autonomy_settings enable row level security;
alter table game.agent_tasks enable row level security;

create policy "guild owners read autonomy settings"
  on game.guild_autonomy_settings for select to authenticated
  using (exists (select 1 from game.guilds g
    where g.id = guild_id and g.owner_id = (select auth.uid())));

create policy "guild owners read own agent tasks"
  on game.agent_tasks for select to authenticated
  using (exists (select 1 from game.guilds g
    where g.id = guild_id and g.owner_id = (select auth.uid())));

revoke all on game.guild_autonomy_settings, game.agent_tasks from public, anon, authenticated;
grant select, insert, update on game.guild_autonomy_settings to service_role;
grant select, insert, update on game.agent_tasks to service_role;

-- Every new Guild receives the approved defaults.
insert into game.guild_autonomy_settings(guild_id, autonomy_mode, risk_policy)
select id, 'hybrid', 'balanced' from game.guilds
on conflict (guild_id) do nothing;

-- Ensure future Guilds inherit the approved policy automatically.
create or replace function game.apply_default_guild_autonomy_policy()
returns trigger
language plpgsql
security definer
set search_path = ''
as $
begin
  insert into game.guild_autonomy_settings(guild_id, autonomy_mode, risk_policy)
  values (new.id, 'hybrid', 'balanced')
  on conflict (guild_id) do nothing;
  return new;
end;
$;

drop trigger if exists trg_guild_default_autonomy_policy on game.guilds;
create trigger trg_guild_default_autonomy_policy
after insert on game.guilds
for each row execute function game.apply_default_guild_autonomy_policy();

revoke all on function game.apply_default_guild_autonomy_policy() from public, anon, authenticated;
grant execute on function game.apply_default_guild_autonomy_policy() to service_role;

commit;
