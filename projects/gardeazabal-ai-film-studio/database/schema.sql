-- GARDEAZABAL AI FILM STUDIO
-- Schema blueprint only. Apply to a dedicated project after organization/cost approval.
-- Do not apply this to the existing Odin project.
create extension if not exists pgcrypto;

create table if not exists public.film_projects (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  logline text,
  format text not null default '12 episodios x 15 minutos',
  visual_style text not null default 'cinematic realism',
  rights_status text not null default 'research_pending_license',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.seasons (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.film_projects(id) on delete cascade,
  season_number integer not null check (season_number > 0),
  title text not null,
  episode_count integer not null default 12 check (episode_count > 0),
  created_at timestamptz not null default now(),
  unique(project_id, season_number)
);

create table if not exists public.episodes (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.film_projects(id) on delete cascade,
  season_id uuid not null references public.seasons(id) on delete cascade,
  episode_number integer not null check (episode_number > 0),
  title text not null,
  target_duration_seconds integer not null default 900,
  synopsis text,
  script_status text not null default 'outline' check (script_status in ('outline','draft','review','approved','locked')),
  rights_clearance text not null default 'pending',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(season_id, episode_number)
);

create table if not exists public.characters (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.film_projects(id) on delete cascade,
  character_code text not null,
  name text not null,
  canonical_description text,
  visual_bible jsonb not null default '{}'::jsonb,
  voice_bible jsonb not null default '{}'::jsonb,
  source_status text not null default 'needs_text_verification',
  approval_status text not null default 'draft',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(project_id, character_code)
);

create table if not exists public.locations (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.film_projects(id) on delete cascade,
  location_code text not null,
  name text not null,
  period_reference text,
  art_direction jsonb not null default '{}'::jsonb,
  approval_status text not null default 'draft',
  created_at timestamptz not null default now(),
  unique(project_id, location_code)
);

create table if not exists public.scenes (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.film_projects(id) on delete cascade,
  episode_id uuid not null references public.episodes(id) on delete cascade,
  scene_number integer not null,
  location_id uuid references public.locations(id) on delete set null,
  heading text,
  scene_description text,
  source_reference text,
  rights_status text not null default 'needs_review',
  created_at timestamptz not null default now(),
  unique(episode_id, scene_number)
);

create table if not exists public.shots (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.film_projects(id) on delete cascade,
  scene_id uuid not null references public.scenes(id) on delete cascade,
  shot_number integer not null,
  shot_type text,
  camera_direction jsonb not null default '{}'::jsonb,
  prompt text,
  duration_seconds numeric(6,2),
  status text not null default 'planned' check (status in ('planned','queued','generated','review','approved','rejected')),
  asset_id uuid,
  created_at timestamptz not null default now(),
  unique(scene_id, shot_number)
);

create table if not exists public.agent_catalog (
  id text primary key,
  name text not null,
  department text not null,
  description text not null,
  enabled boolean not null default true
);

create table if not exists public.agent_tasks (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.film_projects(id) on delete cascade,
  episode_id uuid references public.episodes(id) on delete set null,
  agent_id text not null references public.agent_catalog(id),
  title text not null,
  input_payload jsonb not null default '{}'::jsonb,
  status text not null default 'queued' check (status in ('queued','running','blocked','done','failed','cancelled')),
  approval_status text not null default 'pending' check (approval_status in ('pending','approved','rejected')),
  priority text not null default 'normal' check (priority in ('low','normal','high')),
  estimated_cost numeric(12,4) not null default 0,
  actual_cost numeric(12,4) not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.assets (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.film_projects(id) on delete cascade,
  asset_type text not null,
  asset_code text,
  local_path text not null,
  checksum_sha256 text,
  mime_type text,
  byte_size bigint,
  source_provider text,
  model_name text,
  license_metadata jsonb not null default '{}'::jsonb,
  approval_status text not null default 'pending',
  created_at timestamptz not null default now()
);

create table if not exists public.prompt_templates (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.film_projects(id) on delete cascade,
  template_code text not null,
  version integer not null default 1,
  purpose text not null,
  template text not null,
  variables jsonb not null default '[]'::jsonb,
  approved boolean not null default false,
  created_at timestamptz not null default now(),
  unique(project_id, template_code, version)
);

create table if not exists public.approvals (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.film_projects(id) on delete cascade,
  target_type text not null,
  target_id uuid not null,
  decision text not null check (decision in ('approved','rejected','changes_requested')),
  note text,
  reviewer_id uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.continuity_checks (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.film_projects(id) on delete cascade,
  episode_id uuid references public.episodes(id) on delete cascade,
  shot_id uuid references public.shots(id) on delete cascade,
  check_type text not null,
  result text not null check (result in ('pass','warning','fail')),
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_seasons_project on public.seasons(project_id);
create index if not exists idx_episodes_project on public.episodes(project_id);
create index if not exists idx_scenes_episode on public.scenes(episode_id);
create index if not exists idx_shots_scene on public.shots(scene_id);
create index if not exists idx_tasks_project_status on public.agent_tasks(project_id, status);
create index if not exists idx_assets_project_type on public.assets(project_id, asset_type);
create index if not exists idx_approvals_project on public.approvals(project_id);

-- RLS: every project-owned table is scoped through the owning film_projects row.
alter table public.film_projects enable row level security;
alter table public.seasons enable row level security;
alter table public.episodes enable row level security;
alter table public.characters enable row level security;
alter table public.locations enable row level security;
alter table public.scenes enable row level security;
alter table public.shots enable row level security;
alter table public.agent_catalog enable row level security;
alter table public.agent_tasks enable row level security;
alter table public.assets enable row level security;
alter table public.prompt_templates enable row level security;
alter table public.approvals enable row level security;
alter table public.continuity_checks enable row level security;

create policy "Owners manage their film projects" on public.film_projects
for all to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));

create policy "Owners manage seasons" on public.seasons
for all to authenticated
using (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())))
with check (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())));

create policy "Owners manage episodes" on public.episodes
for all to authenticated
using (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())))
with check (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())));

create policy "Owners manage characters" on public.characters
for all to authenticated
using (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())))
with check (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())));

create policy "Owners manage locations" on public.locations
for all to authenticated
using (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())))
with check (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())));

create policy "Owners manage scenes" on public.scenes
for all to authenticated
using (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())))
with check (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())));

create policy "Owners manage shots" on public.shots
for all to authenticated
using (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())))
with check (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())));

create policy "Authenticated users can read agent catalog" on public.agent_catalog
for select to authenticated using (true);

create policy "Owners manage agent tasks" on public.agent_tasks
for all to authenticated
using (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())))
with check (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())));

create policy "Owners manage assets" on public.assets
for all to authenticated
using (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())))
with check (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())));

create policy "Owners manage prompts" on public.prompt_templates
for all to authenticated
using (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())))
with check (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())));

create policy "Owners manage approvals" on public.approvals
for all to authenticated
using (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())))
with check (
  exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid()))
  and reviewer_id = (select auth.uid())
);

create policy "Owners manage continuity checks" on public.continuity_checks
for all to authenticated
using (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())))
with check (exists (select 1 from public.film_projects p where p.id = project_id and p.owner_id = (select auth.uid())));

-- Explicit grants: table exposure and row policies are separate controls.
grant select, insert, update, delete on public.film_projects, public.seasons, public.episodes,
  public.characters, public.locations, public.scenes, public.shots, public.agent_tasks,
  public.assets, public.prompt_templates, public.approvals, public.continuity_checks to authenticated;
grant select on public.agent_catalog to authenticated;
