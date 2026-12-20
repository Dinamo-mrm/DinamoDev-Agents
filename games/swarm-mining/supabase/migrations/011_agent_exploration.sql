-- M1 exploration: scouts reveal nearby nodes to their Guild, without exposing hidden map data.
begin;

create table if not exists game.guild_discoveries (
  guild_id uuid not null references game.guilds(id) on delete cascade,
  node_id uuid not null references game.mining_nodes(id) on delete cascade,
  discovered_by_task uuid not null references game.agent_tasks(id) on delete restrict,
  discovered_at timestamptz not null default now(),
  primary key (guild_id,node_id)
);

create index if not exists idx_guild_discoveries_recent
  on game.guild_discoveries(guild_id,discovered_at desc);

alter table game.guild_discoveries enable row level security;
revoke all on game.guild_discoveries from public,anon,authenticated;
grant select,insert on game.guild_discoveries to service_role;

create or replace function game.execute_agent_exploration(
  p_task_id uuid,
  p_worker_id text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_task game.agent_tasks%rowtype;
  v_map_code text;
  v_center_x integer;
  v_center_y integer;
  v_radius integer;
  v_found integer := 0;
  v_new integer := 0;
  v_nodes jsonb;
begin
  select * into v_task
    from game.agent_tasks
   where id=p_task_id and status='running'
     and task_type='explore' and worker_id=p_worker_id
     and lease_expires_at > now()
   for update;
  if not found then
    raise exception using errcode='P0001',message='worker_lease_lost_or_invalid_exploration_task';
  end if;

  v_map_code := coalesce(v_task.objective->>'mapCode','island_e_01');
  v_center_x := coalesce((v_task.objective->>'centerX')::integer,7);
  v_center_y := coalesce((v_task.objective->>'centerY')::integer,7);
  v_radius := coalesce((v_task.objective->>'radius')::integer,5);
  if length(v_map_code) > 40 or v_radius < 1 or v_radius > 10 then
    raise exception using errcode='22023',message='invalid_exploration_area';
  end if;

  with nearby as (
    select n.id
      from game.mining_nodes n
     where n.map_code=v_map_code
       and abs(n.cell_x-v_center_x) <= v_radius
       and abs(n.cell_y-v_center_y) <= v_radius
  ), inserted as (
    insert into game.guild_discoveries(guild_id,node_id,discovered_by_task)
    select v_task.guild_id,id,v_task.id from nearby
    on conflict(guild_id,node_id) do nothing
    returning node_id
  )
  select (select count(*) from nearby),(select count(*) from inserted)
    into v_found,v_new;

  select coalesce(jsonb_agg(jsonb_build_object(
    'nodeId',n.id,'mapCode',n.map_code,'x',n.cell_x,'y',n.cell_y,
    'resourceCode',n.resource_code,'remaining',n.remaining,
    'hardness',n.hardness,'rank',n.dungeon_rank,
    'newDiscovery',(d.discovered_by_task=v_task.id)
  ) order by n.cell_y,n.cell_x),'[]'::jsonb)
    into v_nodes
    from game.guild_discoveries d
    join game.mining_nodes n on n.id=d.node_id
   where d.guild_id=v_task.guild_id
     and n.map_code=v_map_code
     and abs(n.cell_x-v_center_x) <= v_radius
     and abs(n.cell_y-v_center_y) <= v_radius;

  return jsonb_build_object(
    'mode','gameplay','action','scout_discovery',
    'taskId',v_task.id,'mapCode',v_map_code,
    'discoveredCount',v_found,'newDiscoveryCount',v_new,'nodes',v_nodes
  );
end;
$fn$;

revoke all on function game.execute_agent_exploration(uuid,text) from public,anon,authenticated;
grant execute on function game.execute_agent_exploration(uuid,text) to service_role;

commit;
