-- M1 excavation balance: initial energy, validated starter tool and energy cost.
begin;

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
  insert into game.guilds(owner_id, name) values (p_user_id, trim(p_name)) returning * into v_guild;

  insert into game.agent_units(guild_id, agent_code, role, rank, status) values
    (v_guild.id, 'scout-01', 'scout', 'E', 'idle'),
    (v_guild.id, 'miner-01', 'miner', 'E', 'idle'),
    (v_guild.id, 'alchemist-01', 'alchemist', 'E', 'idle'),
    (v_guild.id, 'guardian-01', 'guardian', 'E', 'idle'),
    (v_guild.id, 'merchant-01', 'merchant', 'E', 'idle'),
    (v_guild.id, 'qa-01', 'qa', 'E', 'idle');

  insert into game.inventory(guild_id, resource_code, quantity) values
    (v_guild.id, 'gold', 100),
    (v_guild.id, 'energy', 100);

  insert into game.ledger_entries(guild_id, event_type, resource_code, delta, idempotency_key, metadata) values
    (v_guild.id, 'starter_grant', 'gold', 100, 'starter-gold:' || v_guild.id::text, jsonb_build_object('reason', 'M1 guild onboarding grant')),
    (v_guild.id, 'starter_grant', 'energy', 100, 'starter-energy:' || v_guild.id::text, jsonb_build_object('reason', 'M1 guild onboarding grant'));

  select jsonb_agg(jsonb_build_object(
    'id', a.id, 'agentCode', a.agent_code, 'role', a.role, 'rank', a.rank, 'status', a.status
  ) order by a.agent_code) into v_agents
  from game.agent_units a where a.guild_id = v_guild.id;

  return jsonb_build_object(
    'guild', jsonb_build_object('id', v_guild.id, 'name', v_guild.name, 'rank', v_guild.rank, 'createdAt', v_guild.created_at),
    'agents', coalesce(v_agents, '[]'::jsonb),
    'startingGold', 100,
    'startingEnergy', 100
  );
end;
$$;

create or replace function game.excavate_node(
  p_user_id uuid,
  p_guild_id uuid,
  p_node_id uuid,
  p_tool_code text,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_node game.mining_nodes%rowtype;
  v_existing game.ledger_entries%rowtype;
  v_energy numeric(30,8);
begin
  if p_idempotency_key is null or length(p_idempotency_key) < 16 or length(p_idempotency_key) > 128 then
    raise exception using errcode = '22023', message = 'invalid_idempotency_key';
  end if;
  if p_tool_code <> 'pickaxe_e' then
    raise exception using errcode = 'P0001', message = 'tool_not_available';
  end if;
  if not exists (select 1 from game.guilds g where g.id = p_guild_id and g.owner_id = p_user_id) then
    raise exception using errcode = 'P0001', message = 'guild_not_owned';
  end if;

  select * into v_existing from game.ledger_entries where idempotency_key = p_idempotency_key;
  if found then
    if v_existing.guild_id <> p_guild_id or v_existing.event_type <> 'mining_extraction' then
      raise exception using errcode = 'P0001', message = 'idempotency_key_conflict';
    end if;
    return jsonb_build_object('replayed', true, 'resourceCode', v_existing.resource_code,
      'quantity', v_existing.delta, 'ledgerEntryId', v_existing.id);
  end if;

  perform 1 from game.inventory i
    where i.guild_id = p_guild_id and i.resource_code = 'energy' for update;
  select i.quantity into v_energy from game.inventory i
    where i.guild_id = p_guild_id and i.resource_code = 'energy';
  if coalesce(v_energy, 0) < 5 then
    raise exception using errcode = 'P0001', message = 'insufficient_energy';
  end if;

  select * into v_node from game.mining_nodes where id = p_node_id for update;
  if not found or v_node.remaining < 1 then
    raise exception using errcode = 'P0001', message = 'node_depleted_or_missing';
  end if;

  update game.inventory set quantity = quantity - 5, updated_at = now()
    where guild_id = p_guild_id and resource_code = 'energy';
  update game.mining_nodes set remaining = remaining - 1 where id = p_node_id;

  insert into game.inventory(guild_id, resource_code, quantity, updated_at)
    values (p_guild_id, v_node.resource_code, 1, now())
    on conflict (guild_id, resource_code)
    do update set quantity = game.inventory.quantity + 1, updated_at = now();

  insert into game.ledger_entries(guild_id, event_type, resource_code, delta, reference_id, idempotency_key, metadata)
  values
    (p_guild_id, 'mining_extraction', v_node.resource_code, 1, p_node_id, p_idempotency_key,
      jsonb_build_object('mapCode', v_node.map_code, 'cellX', v_node.cell_x, 'cellY', v_node.cell_y, 'toolCode', p_tool_code)),
    (p_guild_id, 'mining_energy_cost', 'energy', -5, p_node_id, 'energy-cost:' || p_idempotency_key,
      jsonb_build_object('toolCode', p_tool_code));

  return jsonb_build_object('replayed', false, 'resourceCode', v_node.resource_code,
    'quantity', 1, 'energyCost', 5, 'energyRemaining', v_energy - 5,
    'remaining', v_node.remaining - 1);
end;
$$;

revoke all on function game.create_guild_with_starter_agents(uuid, text) from public, anon, authenticated;
revoke all on function game.excavate_node(uuid, uuid, uuid, text, text) from public, anon, authenticated;
grant execute on function game.create_guild_with_starter_agents(uuid, text) to service_role;
grant execute on function game.excavate_node(uuid, uuid, uuid, text, text) to service_role;
grant select, insert, update on game.inventory to service_role;
grant select, insert on game.ledger_entries to service_role;

commit;
