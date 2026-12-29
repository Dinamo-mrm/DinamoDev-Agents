# Architecture and deployment decisions

## Nodes
- Toshiba SERVER: API, dashboard, coordinator/Hermes adapter, task state and shared asset root.
- Dell WORKER: worker process, local tools, FFmpeg/Blender where supported, and asset validation.
- SecBrain: shared project storage. Drive letters are node-specific configuration, not hard-coded paths.

Historical network values and drive mappings must be revalidated on the machines before binding services or opening firewall ports. The API defaults to 127.0.0.1.

## Local-first data strategy
- JSON store is used by the MVP so the demo works without creating a paid cloud project.
- Supabase is the future structured metadata/auth layer.
- Large image/audio/video files remain on local/shared storage; the database stores paths, hashes, metadata, provider and licence information.
- No existing unrelated Supabase project is reused.

## Task lifecycle
queued -> approved -> running -> done
queued -> rejected/blocked
running -> failed

The MVP exposes task creation and human approval. A later worker service will claim approved jobs, execute the configured adapter, store outputs, and update task state. No paid model call is triggered by queue creation or approval.

## Model gateway
Use provider adapters with a common interface:
- generateImage(input, references, options)
- generateVideo(input, references, options)
- synthesizeSpeech(text, voiceProfile, options)
- transcribeAudio(input, options)

Adapters are disabled by default. Credentials are loaded only by the server/worker from environment variables. Provider selection, estimated cost, maximum duration, retries and human approval are checked before execution.

## Security
- Default bind address is loopback.
- Optional API token protects local API calls.
- Before LAN exposure: configure a strong random token, firewall allowlist, TLS/reverse proxy and authenticated user sessions.
- Never expose Supabase service-role keys or model API keys to the browser.
- Supabase tables use RLS and explicit grants.
- The rights status remains research/pending until a signed licence is verified.

## Scale-up path
1. Local JSON MVP.
2. Supabase metadata and Auth in a dedicated project.
3. Durable queue (Redis/BullMQ) when multiple workers are online.
4. Worker API on Dell with signed task leases.
5. Image/voice/video provider adapters with cost caps.
6. FFmpeg/DaVinci assembly, continuity checks and delivery pipeline.
