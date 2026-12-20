-- M1 Alchemist: atomic, lease-fenced refining with deterministic recipe and ledger idempotency.
begin;

create table if not exists game.refining_recipes (
  code text primary key,
  output_resource_code text not null references game.resource_catalog(code) on delete restrict,
  output_per_batch numeric(20,8) not null check (output_per_batch > 0),
  input_a_code text not null references game.resource_catalog(code) on delete restrict,
  input_a_per_batch numeric(20,8) not null check (input_a_per_batch > 0),
  input_b_code text references game.resource_catalog(code) on delete restrict,
  input_b_per_batch numeric(20,8) not null default 0 check (input_b_per_batch >= 0),
  energy_per_batch numeric(20,8) not null default 2 check (energy_per_batch >= 0),
  enabled boolean not null default true,
  check ((input_b_code is null and input_b_per_batch = 0) or (input_b_code is not null and input_b_code <> input_a_code and input_b_per_batch > 0))
);

insert into game.refining_recipes
  (code,output_resource_code,output_per_batch,input_a_code,input_a_per_batch,input_b_code,input_b_per_batch,energy_per_batch)
values
  ('crystal_essence','essence',1,'crystal',2,'iron',1,2)
on conflict (code) do nothing;

alter table game.refining_recipes enable row level security;
revoke all on game.refining_recipes from public,anon,authenticated;
grant select on game.refining_recipes to service_role;

create or replace function game.execute_agent_refine(p_task_id uuid,p_worker_id text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_task game.agent_tasks%rowtype;
  v_recipe game.refining_recipes%rowtype;
  v_batches numeric(20,8);
  v_energy_cost numeric(30,8);
  v_a_cost numeric(30,8);
  v_b_cost numeric(30,8);
  v_energy numeric(30,8);
  v_a_stock numeric(30,8);
  v_b_stock numeric(30,8);
  v_output numeric(30,8);
  v_recipe_code text;
  v_result jsonb;
  v_existing game.ledger_entries%rowtype;
begin
  select * into v_task from game.agent_tasks
   where id=p_task_id and status='running' and task_type in ('refine','craft')
     and worker_id=p_worker_id and lease_expires_at > now()
   for update;
  if not found then
    raise exception using errcode='P0001',message='worker_lease_lost_or_invalid_refine_task';
  end if;

  v_recipe_code := coalesce(v_task.objective->>'recipeCode','crystal_essence');
  begin
    v_batches := coalesce((v_task.objective->>'batches')::numeric,1);
  exception when invalid_text_representation then
    raise exception using errcode='22023',message='invalid_refine_batches';
  end;
  if v_batches <= 0 or v_batches > 1000 or scale(v_batches) > 4 then
    raise exception using errcode='22023',message='refine_batches_out_of_range';
  end if;

  select * into v_recipe from game.refining_recipes
   where code=v_recipe_code and enabled;
  if not found then
    raise exception using errcode='P0001',message='refining_recipe_unavailable';
  end if;

  -- A worker may lose its lease after the transaction commits. Replay from the
  -- task-scoped output ledger instead of consuming the ingredients a second time.
  select * into v_existing from game.ledger_entries
   where idempotency_key='refine:'||v_task.id::text||':output';
  if found then
    if v_existing.guild_id <> v_task.guild_id or v_existing.event_type <> 'refine_output'
       or v_existing.resource_code <> v_recipe.output_resource_code then
      raise exception using errcode='P0001',message='refine_idempotency_conflict';
    end if;
    update game.agent_tasks set budget_consumed=true where id=v_task.id;
    return jsonb_build_object('mode','gameplay','action','refine','replayed',true,
      'taskId',v_task.id,'guildId',v_task.guild_id,'recipeCode',v_recipe.code,
      'output',jsonb_build_object('resourceCode',v_existing.resource_code,'quantity',v_existing.delta));
  end if;

  v_a_cost := v_recipe.input_a_per_batch * v_batches;
  v_b_cost := v_recipe.input_b_per_batch * v_batches;
  v_energy_cost := v_recipe.energy_per_batch * v_batches;
  v_output := v_recipe.output_per_batch * v_batches;

  if coalesce((v_task.resource_budget->>'energy')::numeric,0) < v_energy_cost then
    raise exception using errcode='P0001',message='refine_energy_budget_insufficient';
  end if;

  -- Lock resource rows in a stable code order to avoid deadlocks between tasks.
  perform 1 from game.inventory
   where guild_id=v_task.guild_id
     and resource_code in ('energy',v_recipe.input_a_code,v_recipe.input_b_code)
   order by resource_code for update;

  select quantity into v_energy from game.inventory
   where guild_id=v_task.guild_id and resource_code='energy';
  select quantity into v_a_stock from game.inventory
   where guild_id=v_task.guild_id and resource_code=v_recipe.input_a_code;
  if v_recipe.input_b_code is not null then
    select quantity into v_b_stock from game.inventory
     where guild_id=v_task.guild_id and resource_code=v_recipe.input_b_code;
  else
    v_b_stock := 0;
  end if;

  if coalesce(v_energy,0) < v_energy_cost then
    raise exception using errcode='P0001',message='insufficient_energy_for_refine';
  end if;
  if coalesce(v_a_stock,0) < v_a_cost or coalesce(v_b_stock,0) < v_b_cost then
    raise exception using errcode='P0001',message='insufficient_refine_ingredients';
  end if;

  update game.inventory set quantity=quantity-v_energy_cost,updated_at=now()
   where guild_id=v_task.guild_id and resource_code='energy';
  update game.inventory set quantity=quantity-v_a_cost,updated_at=now()
   where guild_id=v_task.guild_id and resource_code=v_recipe.input_a_code;
  if v_recipe.input_b_code is not null then
    update game.inventory set quantity=quantity-v_b_cost,updated_at=now()
     where guild_id=v_task.guild_id and resource_code=v_recipe.input_b_code;
  end if;
  insert into game.inventory(guild_id,resource_code,quantity,updated_at)
   values(v_task.guild_id,v_recipe.output_resource_code,v_output,now())
   on conflict(guild_id,resource_code)
   do update set quantity=game.inventory.quantity+excluded.quantity,updated_at=now();

  insert into game.ledger_entries(guild_id,event_type,resource_code,delta,reference_id,idempotency_key,metadata)
  values
   (v_task.guild_id,'refine_input',v_recipe.input_a_code,-v_a_cost,v_task.id,'refine:'||v_task.id::text||':input-a',
    jsonb_build_object('recipeCode',v_recipe.code,'batches',v_batches)),
   (v_task.guild_id,'refine_output',v_recipe.output_resource_code,v_output,v_task.id,'refine:'||v_task.id::text||':output',
    jsonb_build_object('recipeCode',v_recipe.code,'batches',v_batches)),
   (v_task.guild_id,'refine_energy_cost','energy',-v_energy_cost,v_task.id,'refine:'||v_task.id::text||':energy',
    jsonb_build_object('recipeCode',v_recipe.code,'batches',v_batches));
  if v_recipe.input_b_code is not null then
    insert into game.ledger_entries(guild_id,event_type,resource_code,delta,reference_id,idempotency_key,metadata)
    values(v_task.guild_id,'refine_input',v_recipe.input_b_code,-v_b_cost,v_task.id,
      'refine:'||v_task.id::text||':input-b',
      jsonb_build_object('recipeCode',v_recipe.code,'batches',v_batches));
  end if;

  update game.agent_tasks set budget_consumed=true where id=v_task.id;
  v_result := jsonb_build_object('mode','gameplay','action','refine','taskId',v_task.id,
    'guildId',v_task.guild_id,'recipeCode',v_recipe.code,'batches',v_batches,
    'output',jsonb_build_object('resourceCode',v_recipe.output_resource_code,'quantity',v_output),
    'inputs',jsonb_build_array(
      jsonb_build_object('resourceCode',v_recipe.input_a_code,'quantity',v_a_cost),
      jsonb_build_object('resourceCode',v_recipe.input_b_code,'quantity',v_b_cost)),
    'energyCost',v_energy_cost);
  return v_result;
end;
$fn$;

revoke all on function game.execute_agent_refine(uuid,text) from public,anon,authenticated;
grant execute on function game.execute_agent_refine(uuid,text) to service_role;

commit;
