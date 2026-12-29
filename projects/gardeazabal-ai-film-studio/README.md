# GARDEAZABAL AI FILM STUDIO

MVP 0.1: local-first production control room for a 12-episode, 15-minute Colombian historical drama series.

## Approved operating decisions
- Infrastructure: DinamoDev (Toshiba SERVER + Dell WORKER).
- Asset storage: local/shared SecBrain storage; large media files never go into PostgreSQL.
- Models: hybrid (external generation APIs + local processing).
- Budget: controlled; no paid generation is triggered automatically.
- Rights: adaptation rights remain under investigation. This repository is a pre-production and software prototype, not evidence of an adaptation licence.

## Current MVP scope
- Local production dashboard.
- 25-agent role catalog.
- Persistent local task queue (JSON store).
- Task creation and human approval.
- Health endpoint and storage-path reporting.
- Dell worker heartbeat endpoint and worker process.
- Supabase schema blueprint with RLS; remote database is intentionally not provisioned yet.
- Provider adapters are designed as opt-in integrations; no API keys or generation calls are required for the local demo.

## Requirements
- Node.js 20 or newer.
- npm 10 or newer.
- Windows PowerShell or a POSIX shell.
- No Docker, Redis, GPU, or paid model API is required for the local demo.

## Run locally
From this directory:

```bash
npm install
npm run dev
```

Open http://127.0.0.1:3088.

The first run creates a local JSON database at `./data/film-studio.json`. Set `STUDIO_DATA_DIR` to a writable folder on the Toshiba storage volume if desired.

## DinamoDev node configuration
Use a node-specific `.env` file. Do not assume that old drive mappings or IP addresses are currently mounted.

Toshiba SERVER example:
```env
HOST=127.0.0.1
PORT=3088
STUDIO_DATA_DIR=G:\\SecBrain\\GardeazabalFilmStudio\\data
STUDIO_ASSET_ROOT=G:\\SecBrain\\GardeazabalFilmStudio\\assets
```

Dell WORKER example:
```env
WORKER_ID=dell-worker-01
STUDIO_API_URL=http://<TOSHIBA_LAN_IP>:3088
STUDIO_API_TOKEN=<shared-long-random-token>
STUDIO_ASSET_ROOT=Z:\\SecBrain\\GardeazabalFilmStudio\\assets
```

The Toshiba API should remain bound to localhost until firewall rules, authentication and LAN access have been configured. Never expose the service publicly without authentication and TLS.

## Dell worker heartbeat
On the Dell, copy `.env.example` to `.env`, set `STUDIO_API_URL`, `STUDIO_API_TOKEN` and `WORKER_ID`, then run `npm run worker`. The worker reports its heartbeat and capabilities; it does not yet execute image/video generation jobs.

## Supabase
- `database/schema.sql` is the reviewed schema blueprint.
- Do not use the existing Odin Supabase project for this application.
- A separate Supabase project must be created after the owner selects the organization and confirms any quoted cost.
- Keep the Supabase secret/service-role key on the server only.
- The browser must never receive service-role credentials.
- RLS is enabled on every application table; project rows are scoped to their owner.

## Project structure
- `apps/api/server.js`: Express API and local persistent queue.
- `apps/dashboard/`: static dashboard served by the API.
- `agents/agents.json`: canonical 25-role catalog.
- `database/schema.sql`: Supabase/Postgres schema blueprint.
- `docs/architecture.md`: deployment and security decisions.

## Current limitations
This MVP is a local production-control prototype. It does not yet generate images, video, voices, or finished episodes. The provider gateway, Dell worker executor, durable distributed queue, Supabase connection and media pipeline are later implementation stages. A task marked approved is a human approval record, not proof that a model job has run.
