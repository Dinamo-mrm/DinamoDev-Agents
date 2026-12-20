-- Swarm Mining M1 RPC: atomic, idempotent excavation.
-- Apply only to the dedicated Swarm Mining Supabase project.
begin;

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
  v_resource_name text;
  v_quantity numeric(30,8);
begin
  if p_idempotency_key is null or length(p_idempotency_key) < 16 or length(p_idempotency_key) > 128 then
    raise exception using errcode = '22023', message = 'invalid_idempotency_key';
  end if;
  if p_tool_code is null or length(trim(p_tool_code)) = 0 then
    raise exception using errcode = '22023', message = 'invalid_tool_code';
  end if;

  if not exists (
    select 1 from game.guilds g
    where g.id = p_guild_id and g.owner_id = p_user_id
  ) then
    raise exception using errcode = 'P0001', message = 'guild_not_owned';
  end if;

  select * into v_existing
  from game.ledger_entries
  where idempotency_key = p_idempotency_key;

  if found then
    if v_existing.guild_id <> p_guild_id or v_existing.event_type <> 'mining_extraction' then
      raise exception using errcode = 'P0001', message = 'idempotency_key_conflict';
    end if;
    return jsonb_build_object(
      'replayed', true,
      'resourceCode', v_existing.resource_code,
      'quantity', v_existing.delta,
      'ledgerEntryId', v_existing.id
    );
  end if;

  select * into v_node
  from game.mining_nodes
  where id = p_node_id
  for update;

  if not found or v_node.remaining < 1 then
    raise exception using errcode = 'P0001', message = 'node_depleted_or_missing';
  end if;

  update game.mining_nodes
  set remaining = remaining - 1
  where id = p_node_id;

  insert into game.inventory(guild_id, resource_code, quantity, updated_at)
  values (p_guild_id, v_node.resource_code, 1, now())
  on conflict (guild_id, resource_code)
  do update set quantity = game.inventory.quantity + 1, updated_at = now();

  insert into game.ledger_entries(
    guild_id, event_type, resource_code, delta, reference_id,
    idempotency_key, metadata
  ) values (
    p_guild_id, 'mining_extraction', v_node.resource_code, 1, p_node_id,
    p_idempotency_key,
    jsonb_build_object(
      'mapCode', v_node.map_code,
      'cellX', v_node.cell_x,
      'cellY', v_node.cell_y,
      'toolCode', p_tool_code
    )
  )
  returning * into v_existing;

  return jsonb_build_object(
    'replayed', false,
    'resourceCode', v_node.resource_code,
    'quantity', 1,
    'remaining', v_node.remaining - 1,
    'ledgerEntryId', v_existing.id
  );
end;
$$;

revoke all on function game.excavate_node(uuid, uuid, uuid, text, text) from public, anon, authenticated;
grant execute on function game.excavate_node(uuid, uuid, uuid, text, text) to service_role;

insert into game.mining_nodes(map_code, cell_x, cell_y, resource_code, remaining, hardness, dungeon_rank)
values
  ('island_e_01', 7, 7, 'stone', 120, 1, 'E'),
  ('island_e_01', 13, 6, 'iron', 80, 2, 'E'),
  ('island_e_01', 16, 10, 'crystal', 30, 4, 'E'),
  ('island_e_01', 5, 13, 'stone', 100, 1, 'E')
on conflict (map_code, cell_x, cell_y) do nothing;

commit;
