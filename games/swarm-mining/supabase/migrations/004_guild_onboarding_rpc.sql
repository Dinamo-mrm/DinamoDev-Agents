-- Atomic Guild onboarding: create the Guild and its starter swarm in one transaction.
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
    'agents', coalesce(v_agents, '[]'::jsonb)
  );
end;
$$;

revoke all on function game.create_guild_with_starter_agents(uuid, text) from public, anon, authenticated;
grant execute on function game.create_guild_with_starter_agents(uuid, text) to service_role;

commit;
