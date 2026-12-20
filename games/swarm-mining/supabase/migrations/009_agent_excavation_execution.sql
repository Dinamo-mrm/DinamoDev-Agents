-- M1: execute one real, idempotent excavation from a leased agent task.
begin;

create or replace function game.execute_agent_excavation(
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
  v_node_id uuid;
  v_tool_code text;
  v_budget_energy numeric(20,8);
  v_result jsonb;
begin
  select * into v_task
    from game.agent_tasks
   where id=p_task_id
     and status='running'
     and task_type='excavate'
     and worker_id=p_worker_id
     and lease_expires_at > now()
   for update;

  if not found then
    raise exception using errcode='P0001',message='worker_lease_lost_or_invalid_excavation_task';
  end if;

  if jsonb_typeof(v_task.objective) <> 'object'
     or coalesce(v_task.objective->>'nodeId','') = '' then
    raise exception using errcode='22023',message='excavation_node_id_required';
  end if;

  begin
    v_node_id := (v_task.objective->>'nodeId')::uuid;
  exception when invalid_text_representation then
    raise exception using errcode='22023',message='invalid_excavation_node_id';
  end;

  v_tool_code := coalesce(v_task.objective->>'toolCode','pickaxe_e');
  v_budget_energy := coalesce((v_task.resource_budget->>'energy')::numeric,0);
  if v_budget_energy < 5 then
    raise exception using errcode='P0001',message='excavation_energy_budget_below_cost';
  end if;

  v_result := game.excavate_node(
    v_task.requested_by,
    v_task.guild_id,
    v_node_id,
    v_tool_code,
    'agent-excavation:' || v_task.id::text
  );

  -- Once the atomic extraction has committed, the reserved budget is spent,
  -- even if the worker later loses its lease before finalizing the task.
  update game.agent_tasks set budget_consumed=true where id=v_task.id;

  return jsonb_build_object(
    'mode','gameplay',
    'action','excavate_node',
    'taskId',v_task.id,
    'guildId',v_task.guild_id,
    'nodeId',v_node_id,
    'result',v_result
  );
end;
$fn$;

revoke all on function game.execute_agent_excavation(uuid,text) from public,anon,authenticated;
grant execute on function game.execute_agent_excavation(uuid,text) to service_role;

commit;
