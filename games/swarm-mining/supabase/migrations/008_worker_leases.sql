-- M1 worker leases: recover abandoned tasks and fence task finalization by worker.
begin;

alter table game.agent_tasks
  add column if not exists worker_id text,
  add column if not exists heartbeat_at timestamptz,
  add column if not exists lease_expires_at timestamptz,
  add column if not exists attempts integer not null default 0 check (attempts >= 0),
  add column if not exists max_attempts integer not null default 3 check (max_attempts between 1 and 10);

create index if not exists idx_agent_tasks_expired_leases
  on game.agent_tasks(lease_expires_at)
  where status = 'running';

-- Replaces the unfenced finalizer: only the worker holding the active lease may finish.
drop function if exists game.finish_agent_task(uuid, boolean, jsonb);

create or replace function game.claim_next_agent_task(p_worker_id text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_task game.agent_tasks%rowtype;
  v_policy game.guild_autonomy_settings%rowtype;
  v_agent game.agent_units%rowtype;
  v_active integer;
  v_required_role text;
begin
  if p_worker_id is null or length(trim(p_worker_id)) < 3 or length(p_worker_id) > 100 then
    raise exception using errcode='22023', message='invalid_worker_id';
  end if;

  -- Expire queued tasks outside the Guild's offline window so they cannot occupy capacity forever.
  update game.agent_tasks t
     set status='failed', finished_at=now(),
         result=coalesce(t.result,'{}'::jsonb) || jsonb_build_object('failureReason','task_expired_offline_window')
    from game.guild_autonomy_settings s
   where s.guild_id=t.guild_id and t.status='queued'
     and t.created_at < now() - make_interval(hours => s.max_offline_hours);

  -- Recover expired work. Exhausted tasks fail closed; retryable tasks return to queue.
  update game.agent_tasks
     set status='failed', finished_at=now(), worker_id=null,
         lease_expires_at=null,
         result=coalesce(result,'{}'::jsonb) || jsonb_build_object('failureReason','worker_lease_expired_max_attempts')
   where status='running' and lease_expires_at < now() and attempts >= max_attempts;

  update game.agent_units a
     set status='idle'
    from game.agent_tasks t
   where t.agent_unit_id=a.id and t.status='failed'
     and t.result->>'failureReason'='worker_lease_expired_max_attempts'
     and a.status='working';

  update game.agent_units a
     set status='idle'
    from game.agent_tasks t
   where t.agent_unit_id=a.id and t.status='running'
     and t.lease_expires_at < now() and t.attempts < t.max_attempts
     and a.status='working';

  update game.agent_tasks
     set status='queued', agent_unit_id=null, worker_id=null,
         heartbeat_at=null, lease_expires_at=null
   where status='running' and lease_expires_at < now() and attempts < max_attempts;

  select t.* into v_task
    from game.agent_tasks t
    join game.guild_autonomy_settings s on s.guild_id=t.guild_id
   where t.status='queued'
     and s.autonomy_mode='hybrid'
     and t.created_at >= now() - make_interval(hours => s.max_offline_hours)
   order by t.priority desc, t.created_at
   limit 1
   for update of t skip locked;

  if not found then return jsonb_build_object('claimed',false); end if;

  select * into v_policy from game.guild_autonomy_settings
   where guild_id=v_task.guild_id for update;
  select count(*) into v_active from game.agent_tasks
   where guild_id=v_task.guild_id and status='running';
  if v_active >= v_policy.max_concurrent_tasks then
    return jsonb_build_object('claimed',false,'reason','concurrency_limit');
  end if;

  v_required_role := case v_task.task_type
    when 'explore' then 'scout'
    when 'excavate' then 'miner'
    when 'refine' then 'alchemist'
    when 'craft' then 'alchemist'
    when 'deliver' then 'merchant'
    when 'quality_check' then 'qa'
  end;

  select * into v_agent from game.agent_units
   where guild_id=v_task.guild_id and role=v_required_role and status='idle'
   order by agent_code limit 1 for update skip locked;
  if not found then return jsonb_build_object('claimed',false,'reason','no_available_agent'); end if;

  update game.agent_units set status='working' where id=v_agent.id;
  update game.agent_tasks
     set status='running', agent_unit_id=v_agent.id,
         started_at=coalesce(started_at,now()), worker_id=p_worker_id,
         heartbeat_at=now(), lease_expires_at=now()+interval '60 seconds',
         attempts=attempts+1
   where id=v_task.id returning * into v_task;

  return jsonb_build_object(
    'claimed',true,'task',to_jsonb(v_task),
    'agent',jsonb_build_object('id',v_agent.id,'agentCode',v_agent.agent_code,'role',v_agent.role),
    'workerId',p_worker_id
  );
end;
$fn$;

create or replace function game.heartbeat_agent_task(p_task_id uuid,p_worker_id text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare v_task game.agent_tasks%rowtype;
begin
  update game.agent_tasks
     set heartbeat_at=now(), lease_expires_at=now()+interval '60 seconds'
   where id=p_task_id and status='running' and worker_id=p_worker_id
     and lease_expires_at > now()
  returning * into v_task;
  if not found then
    raise exception using errcode='P0001', message='worker_lease_lost';
  end if;
  return jsonb_build_object('taskId',v_task.id,'leaseExpiresAt',v_task.lease_expires_at);
end;
$fn$;

create or replace function game.finish_agent_task(
  p_task_id uuid,p_worker_id text,p_success boolean,p_result jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare v_task game.agent_tasks%rowtype;
begin
  update game.agent_tasks
     set status=case when p_success then 'completed' else 'failed' end,
         result=coalesce(p_result,'{}'::jsonb), finished_at=now(),
         worker_id=null, heartbeat_at=null, lease_expires_at=null
   where id=p_task_id and status='running' and worker_id=p_worker_id
     and lease_expires_at > now()
  returning * into v_task;
  if not found then
    raise exception using errcode='P0001', message='worker_lease_lost_or_task_not_running';
  end if;
  if v_task.agent_unit_id is not null then
    update game.agent_units set status='idle'
     where id=v_task.agent_unit_id and status='working';
  end if;
  return to_jsonb(v_task);
end;
$fn$;


create or replace function game.set_agent_task_status(p_user_id uuid,p_guild_id uuid,p_task_id uuid,p_status text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare v_task game.agent_tasks%rowtype; v_previous_agent_id uuid;
begin
  if p_status not in ('queued','paused','cancelled') then
    raise exception using errcode='22023',message='invalid_player_task_status';
  end if;
  if not exists(select 1 from game.guilds where id=p_guild_id and owner_id=p_user_id) then
    raise exception using errcode='P0001',message='guild_not_owned';
  end if;

  select agent_unit_id into v_previous_agent_id
    from game.agent_tasks
   where id=p_task_id and guild_id=p_guild_id
     and status in ('queued','running','paused')
   for update;
  if not found then
    raise exception using errcode='P0001',message='task_not_available';
  end if;

  update game.agent_tasks
     set status=p_status,
         finished_at=case when p_status='cancelled' then now() else null end,
         agent_unit_id=case when p_status='queued' then null else agent_unit_id end,
         worker_id=null, heartbeat_at=null, lease_expires_at=null
   where id=p_task_id and guild_id=p_guild_id
     and status in ('queued','running','paused')
  returning * into v_task;
  if not found then
    raise exception using errcode='P0001',message='task_not_available';
  end if;

  if v_previous_agent_id is not null and p_status in ('queued','paused','cancelled') then
    update game.agent_units set status='idle'
     where id=v_previous_agent_id and status='working';
  end if;
  return to_jsonb(v_task);
end;
$fn$;

revoke all on function game.set_agent_task_status(uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function game.set_agent_task_status(uuid,uuid,uuid,text) to service_role;
revoke all on function game.claim_next_agent_task(text) from public,anon,authenticated;
revoke all on function game.heartbeat_agent_task(uuid,text) from public,anon,authenticated;
revoke all on function game.finish_agent_task(uuid,text,boolean,jsonb) from public,anon,authenticated;
grant execute on function game.claim_next_agent_task(text) to service_role;
grant execute on function game.heartbeat_agent_task(uuid,text) to service_role;
grant execute on function game.finish_agent_task(uuid,text,boolean,jsonb) to service_role;

commit;
