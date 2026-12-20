-- DinamoDev Swarm Mining M1
-- Draft migration only. Apply to a dedicated Swarm Mining Supabase project after review.
begin;

create schema if not exists game;

create table if not exists game.player_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (length(trim(display_name)) between 2 and 40),
  created_at timestamptz not null default now()
);

create table if not exists game.guilds (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete restrict,
  name text not null check (length(trim(name)) between 3 and 40),
  rank text not null default 'E' check (rank in ('E','D','C','B','A','S')),
  created_at timestamptz not null default now(),
  unique (owner_id)
);

create table if not exists game.agent_units (
  id uuid primary key default gen_random_uuid(),
  guild_id uuid not null references game.guilds(id) on delete cascade,
  agent_code text not null,
  role text not null check (role in ('scout','miner','alchemist','guardian','merchant','qa')),
  rank text not null default 'E' check (rank in ('E','D','C','B','A','S')),
  status text not null default 'idle' check (status in ('idle','queued','working','resting','disabled')),
  created_at timestamptz not null default now(),
  unique (guild_id, agent_code)
);

create table if not exists game.resource_catalog (
  code text primary key,
  display_name text not null,
  resource_type text not null check (resource_type in ('raw','refined','currency','energy')),
  tradable boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists game.inventory (
  guild_id uuid not null references game.guilds(id) on delete cascade,
  resource_code text not null references game.resource_catalog(code) on delete restrict,
  quantity numeric(30,8) not null default 0 check (quantity >= 0),
  updated_at timestamptz not null default now(),
  primary key (guild_id, resource_code)
);

create table if not exists game.mining_nodes (
  id uuid primary key default gen_random_uuid(),
  map_code text not null default 'island_e_01',
  cell_x integer not null,
  cell_y integer not null,
  resource_code text not null references game.resource_catalog(code) on delete restrict,
  remaining numeric(20,4) not null check (remaining >= 0),
  hardness integer not null default 1 check (hardness between 1 and 100),
  dungeon_rank text not null default 'E' check (dungeon_rank in ('E','D','C','B','A','S')),
  unique (map_code, cell_x, cell_y)
);

create table if not exists game.market_orders (
  id uuid primary key default gen_random_uuid(),
  guild_id uuid not null references game.guilds(id) on delete restrict,
  resource_code text not null references game.resource_catalog(code) on delete restrict,
  side text not null check (side in ('sell','buy')),
  quantity numeric(30,8) not null check (quantity > 0),
  unit_price numeric(30,8) not null check (unit_price > 0),
  status text not null default 'open' check (status in ('open','filled','cancelled','expired')),
  created_at timestamptz not null default now(),
  expires_at timestamptz,
  check (expires_at is null or expires_at > created_at)
);

-- Append-only accounting journal. Corrections must be compensating entries.
create table if not exists game.ledger_entries (
  id uuid primary key default gen_random_uuid(),
  guild_id uuid not null references game.guilds(id) on delete restrict,
  event_type text not null,
  resource_code text not null references game.resource_catalog(code) on delete restrict,
  delta numeric(30,8) not null check (delta <> 0),
  reference_id uuid,
  idempotency_key text not null unique,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_game_ledger_guild_created
  on game.ledger_entries(guild_id, created_at desc);
create index if not exists idx_game_market_open
  on game.market_orders(status, resource_code, created_at desc);

create table if not exists game.wallet_links (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  wallet_address text not null check (wallet_address ~ '^0x[a-fA-F0-9]{40}$'),
  chain_id bigint,
  verified_at timestamptz not null,
  created_at timestamptz not null default now(),
  unique (user_id, wallet_address)
);

-- Defense in depth. The game schema is private; clients must use the Game API.
alter table game.player_profiles enable row level security;
alter table game.guilds enable row level security;
alter table game.agent_units enable row level security;
alter table game.resource_catalog enable row level security;
alter table game.inventory enable row level security;
alter table game.mining_nodes enable row level security;
alter table game.market_orders enable row level security;
alter table game.ledger_entries enable row level security;
alter table game.wallet_links enable row level security;

create policy "players read own profile"
  on game.player_profiles for select to authenticated
  using (user_id = (select auth.uid()));

create policy "players read own guild"
  on game.guilds for select to authenticated
  using (owner_id = (select auth.uid()));

create policy "guild owners read own agents"
  on game.agent_units for select to authenticated
  using (exists (
    select 1 from game.guilds g
    where g.id = guild_id and g.owner_id = (select auth.uid())
  ));

create policy "authenticated read resource catalog"
  on game.resource_catalog for select to authenticated using (true);

create policy "guild owners read own inventory"
  on game.inventory for select to authenticated
  using (exists (
    select 1 from game.guilds g
    where g.id = guild_id and g.owner_id = (select auth.uid())
  ));

create policy "authenticated read mine map"
  on game.mining_nodes for select to authenticated using (true);

create policy "guild owners read own market orders"
  on game.market_orders for select to authenticated
  using (exists (
    select 1 from game.guilds g
    where g.id = guild_id and g.owner_id = (select auth.uid())
  ));

create policy "guild owners read own ledger"
  on game.ledger_entries for select to authenticated
  using (exists (
    select 1 from game.guilds g
    where g.id = guild_id and g.owner_id = (select auth.uid())
  ));

create policy "players read own wallet links"
  on game.wallet_links for select to authenticated
  using (user_id = (select auth.uid()));

-- Do not expose write access to clients. Server-side Game API validates all mutations.
revoke all on schema game from public, anon, authenticated;
revoke all on all tables in schema game from public, anon, authenticated;
revoke update, delete, truncate on game.ledger_entries from public, anon, authenticated;

insert into game.resource_catalog(code, display_name, resource_type, tradable) values
  ('gold', 'Oro', 'currency', true),
  ('stone', 'Piedra', 'raw', true),
  ('iron', 'Hierro', 'raw', true),
  ('crystal', 'Cristal', 'raw', true),
  ('essence', 'Esencia', 'refined', true),
  ('energy', 'Energía', 'energy', false)
on conflict (code) do nothing;

commit;
