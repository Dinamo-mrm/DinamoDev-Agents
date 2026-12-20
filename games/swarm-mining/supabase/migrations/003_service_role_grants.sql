-- Grant the dedicated server role the minimum required access to the private game schema.
-- Ensure the Supabase project's API "Exposed schemas" includes game for server-side PostgREST calls.
begin;
grant usage on schema game to service_role;
grant select, insert, update on
  game.player_profiles,
  game.guilds,
  game.agent_units,
  game.resource_catalog,
  game.inventory,
  game.mining_nodes,
  game.market_orders,
  game.wallet_links
to service_role;
grant select, insert on game.ledger_entries to service_role;
grant execute on function game.excavate_node(uuid, uuid, uuid, text, text) to service_role;
commit;
