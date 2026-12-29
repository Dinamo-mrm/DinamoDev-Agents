# Worker protocol — Dell WORKER

## Purpose
The first worker release verifies Toshiba-to-Dell connectivity by sending authenticated heartbeats. It does not claim or execute generation tasks.

## Start
1. Start the API on Toshiba.
2. Keep the API on loopback until LAN firewall and authentication are configured.
3. When ready for LAN, bind the API to the Toshiba LAN interface (or a protected reverse proxy), set a long random `STUDIO_API_TOKEN`, and allow only the Dell's LAN address through the firewall.
4. On Dell, set `STUDIO_API_URL`, `STUDIO_API_TOKEN` and `WORKER_ID`.
5. Run `npm run worker`.

## Heartbeat
POST `/api/workers/heartbeat` with worker ID, hostname, platform and capability labels. The API stores the latest heartbeat in the local JSON store. GET `/api/workers` returns registered workers.

## Next worker release
- Durable task leasing with lease expiry.
- Idempotency key and attempt counter.
- Local asset staging and checksum validation.
- Provider adapter selection and cost gate.
- Result upload to SecBrain and metadata registration.
- Explicit task completion/failure acknowledgement.

No worker may call a paid generation provider until the task is approved, the provider is enabled, and estimated cost is within the configured cap.
