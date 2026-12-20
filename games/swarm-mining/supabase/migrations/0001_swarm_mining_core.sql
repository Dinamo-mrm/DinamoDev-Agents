-- Swarm Mining Module 1 — draft migration.
-- Review and apply only to a dedicated game Supabase project, never the ODIN project.
create extension if not exists pgcrypto;

create table if not exists public.game_guilds (
  id uuid primary key default gen_random_uuid(),
  owner_user_id uuid not null references auth.users(id) on delete restrict,
  name text not null check (char_length(name) between 3 and 40),
  rank text not null default 'E' check (rank in ('E','D','C','B','A','S')),
  created_at timestamptz not null default now()
);

create table if not exists public.game_guild_members (
  guild_id uuid not null references public.game_guilds(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  member_role text not null default 'owner' check (member_role in ('owner','officer','member')),
  joined_at timestamptz not null default now(),
  primary key (guild_id, user_id)
);

create table if not exists public.game_resource_catalog (
  resource_code text primary key,
  display_name text not null,
  resource_class text not null check (resource_class in ('ore','refined','currency','energy','essence')),
  is_tradeable boolean not null default false
);

create table if not exists public.game_inventory (
  guild_id uuid not null references public.game_guilds(id) on delete cascade,
  resource_code text not null references public.game_resource_catalog(resource_code),
  quantity bigint not null default 0 check (quantity >= 0),
  updated_at timestamptz not null default now(),
  primary key (guild_id, resource_code)
);

create table if not exists public.game_mining_nodes (
  id uuid primary key default gen_random_uuid(),
  node_code text not null unique,
  resource_code text not null references public.game_resource_catalog(resource_code),
  remaining bigint not null check (remaining >= 0),
  max_yield integer not null check (max_yield > 0),
  cooldown_seconds integer not null default 30 check (cooldown_seconds >= 0),
  enabled boolean not null default true
);

create table if not exists public.game_mining_operations (
  id uuid primary key default gen_random_uuid(),
  idempotency_key text not null unique,
  guild_id uuid not null references public.game_guilds(id) on delete restrict,
  node_id uuid not null references public.game_mining_nodes(id) on delete restrict,
  resource_code text not null references public.game_resource_catalog(resource_code),
  quantity bigint not null check (quantity > 0),
  created_at timestamptz not null default now()
);

create table if not exists public.game_market_listings (
  id uuid primary key default gen_random_uuid(),
  seller_guild_id uuid not null references public.game_guilds(id) on delete restrict,
  resource_code text not null references public.game_resource_catalog(resource_code),
  quantity bigint not null check (quantity > 0),
  unit_price bigint not null check (unit_price > 0),
  status text not null default 'open' check (status in ('open','filled','cancelled')),
  created_at timestamptz not null default now()
);

create table if not exists public.game_trades (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.game_market_listings(id) on delete restrict,
  buyer_guild_id uuid not null references public.game_guilds(id) on delete restrict,
  seller_guild_id uuid not null references public.game_guilds(id) on delete restrict,
  resource_code text not null references public.game_resource_catalog(resource_code),
  quantity bigint not null check (quantity > 0),
  gross_amount bigint not null check (gross_amount > 0),
  fee_amount bigint not null check (fee_amount >= 0),
  net_amount bigint not null check (net_amount >= 0),
  status text not null default 'pending' check (status in ('pending','settled','reversed','rejected')),
  idempotency_key text not null unique,
  created_at timestamptz not null default now(),
  settled_at timestamptz
);

create table if not exists public.game_ledger (
  id bigint generated always as identity primary key,
  trade_id uuid references public.game_trades(id) on delete restrict,
  guild_id uuid not null references public.game_guilds(id) on delete restrict,
  account_code text not null,
  asset_code text not null,
  direction text not null check (direction in ('debit','credit')),
  amount bigint not null check (amount > 0),
  idempotency_key text not null,
  created_at timestamptz not null default now(),
  unique (idempotency_key, guild_id, account_code, direction)
);

alter table public.game_guilds enable row level security;
alter table public.game_guild_members enable row level security;
alter table public.game_resource_catalog enable row level security;
alter table public.game_inventory enable row level security;
alter table public.game_mining_nodes enable row level security;
alter table public.game_mining_operations enable row level security;
alter table public.game_market_listings enable row level security;
alter table public.game_trades enable row level security;
alter table public.game_ledger enable row level security;

create policy "guild members can read their guilds"
on public.game_guilds for select to authenticated
using (exists (
  select 1 from public.game_guild_members gm
  where gm.guild_id = id and gm.user_id = (select auth.uid())
));

create policy "members can read guild membership"
on public.game_guild_members for select to authenticated
using (user_id = (select auth.uid()) or exists (
  select 1 from public.game_guild_members gm
  where gm.guild_id = game_guild_members.guild_id and gm.user_id = (select auth.uid())
));

create policy "authenticated users can read resource catalog"
on public.game_resource_catalog for select to authenticated using (true);

create policy "guild members can read inventory"
on public.game_inventory for select to authenticated
using (exists (
  select 1 from public.game_guild_members gm
  where gm.guild_id = game_inventory.guild_id and gm.user_id = (select auth.uid())
));

create policy "authenticated users can read enabled mining nodes"
on public.game_mining_nodes for select to authenticated using (enabled = true);

create policy "guild members can read own mining operations"
on public.game_mining_operations for select to authenticated
using (exists (
  select 1 from public.game_guild_members gm
  where gm.guild_id = game_mining_operations.guild_id and gm.user_id = (select auth.uid())
));

create policy "authenticated users can read open market listings"
on public.game_market_listings for select to authenticated
using (status = 'open' or exists (
  select 1 from public.game_guild_members gm
  where gm.guild_id = game_market_listings.seller_guild_id and gm.user_id = (select auth.uid())
));

create policy "trade parties can read trades"
on public.game_trades for select to authenticated
using (
  exists (select 1 from public.game_guild_members gm where gm.guild_id = buyer_guild_id and gm.user_id = (select auth.uid()))
  or exists (select 1 from public.game_guild_members gm where gm.guild_id = seller_guild_id and gm.user_id = (select auth.uid()))
);

create policy "guild members can read own ledger"
on public.game_ledger for select to authenticated
using (exists (
  select 1 from public.game_guild_members gm
  where gm.guild_id = game_ledger.guild_id and gm.user_id = (select auth.uid())
));

-- Deliberately no client INSERT/UPDATE/DELETE policies on inventory, operations,
-- trades or ledger. A trusted backend transaction layer must perform mutations.
