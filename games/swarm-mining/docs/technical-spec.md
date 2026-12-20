# Technical Specification — DinamoDev Swarm Mining / Module 1

## 1. Product definition

A single-player-first, isometric 2.5D guild-management and mining game. The player's guild occupies a fortified island inspired by the supplied top-down fortress map. The world combines exploration, ant-colony logistics, bee-swarm resource loops, dungeon progression and a Solo-Leveling-inspired hunter/guild progression fantasy. All names, characters, art and lore must be original; use genre mechanics, not copyrighted franchise assets.

## 2. Approved configuration

- Wallet preference: MetaMask.
- Economy: hybrid.
- Camera: isometric.
- Chain: undecided; do not deploy contracts until chain evaluation and explicit approval.
- Engine: Godot 4.x, GDScript.
- Existing agency integration: DinamoDev Agents / Hermes / SecBrain / Dell worker.
- Existing repository: `Dinamo-mrm/DinamoDev-Agents`.
- Implementation branch: `feat/swarm-mining-module-1`.

## 3. Module 1 player journey

1. Create player profile and guild (offline demo profile first).
2. Enter the fortified island and learn movement/interactions.
3. Recruit/unlock the initial seven role archetypes.
4. Explore the first E-rank mine/dungeon.
5. Extract ore and other non-financial game resources.
6. Refine resources into saleable game goods.
7. List and complete internal-market trades.
8. Review treasury, fees, agent work log and unlock D-rank progression.

## 4. Fortress mapping

- Bridge / gate: arrival, authentication and guild security.
- Central courtyard: guild hub, quest board and player spawn.
- Great hall: Guild Master / Hermes command interface.
- Side chambers: the 11 DinamoDev departments.
- Towers: security and observability.
- Basement and underground tunnels: mining, refining and storage.
- Forest perimeter: exploration nodes and gathering.
- Dungeon gate: mission entry and difficulty selection.

The original 11 departments remain represented: Direction, AI, Automation, Marketing, Training, Cybersecurity, Neuroscience, Infrastructure, Human Resources, Customer Support and Presentation Hall.

## 5. Core systems

### 5.1 Player and progression
- Player profile, guild membership, XP, reputation and unlock flags.
- Hunter rank E→D→C→B→A→S is a progression label, not a financial tier.
- Agent skill ranks are per-skill; never infer all-round capability from one score.

### 5.2 Agent swarm
Each agent is a role binding over existing DinamoDev agents, not necessarily a separate model:
- Hermes / Guild Master: dispatch, approvals, limits and orchestration.
- Scout: discovery and exploration.
- Miner: resource extraction and gathering.
- Alchemist: refinement and crafting.
- Guardian: security, policy and threat detection.
- Merchant: listings, pricing and trade proposals.
- QA / Healer: validation, recovery and evidence.

The game client displays state; Hermes and the worker execute approved tasks server-side. NPC animations must not be presented as proof that a real agent completed work.

### 5.3 Mining and crafting
- Nodes have resource type, remaining quantity, difficulty, respawn/cooldown and tool requirement.
- Every extraction has a unique operation ID and idempotency key.
- Server validates guild ownership, tool, stamina/energy, node availability and cooldown.
- Refining consumes inputs and creates outputs using versioned recipes.
- Demo mode uses deterministic seeded data.

### 5.4 Internal market and passive accrual
- Passive accrual means completed, matched trades or service contracts, not simply time online.
- A listing does not create value; a completed settlement does.
- Net proceeds = sale value − marketplace fee − production cost − reserve/tax if configured.
- No guaranteed yield, APR, token price, or investment return.
- Use a double-entry-style append-only ledger. Balances are derived from posted ledger entries or maintained transactionally with reconciliation.
- Trades are atomic: buyer debit, seller credit, fee credit, inventory transfer and trade status commit together or all roll back.
- Demo currency is explicitly non-transferable and has no cash value.

### 5.5 Wallet and Web3 boundary
- MetaMask is a wallet connection preference, not a requirement to play.
- Wallet connection uses SIWE/EIP-4361-style nonce challenge and signature verification on the server; never request seed phrases/private keys.
- Store public address, chain ID, verification timestamp and consent; do not store private keys.
- Wallet linking and on-chain settlement are separate capabilities.
- Web3 adapter remains disabled until chain selection, threat model, legal review, contract audit and explicit production approval.
- Never expose signing secrets or privileged API keys to Godot.
- Testnet first; user confirms every transaction. No autonomous transfer of user funds.

## 6. Architecture

### Client
Godot 4.x:
- Isometric world and camera.
- Player movement and interaction.
- HUD, inventory, quest log, guild/agent panel and marketplace.
- Offline demo adapter for development.
- API client adapter added only after backend contract is agreed.

### Game API
Node.js/TypeScript service in the existing DinamoDev API:
- Auth/session verification.
- Guild, player, mission and inventory endpoints.
- Mining/production commands.
- Marketplace matching and settlement.
- Ledger posting and reconciliation.
- Agent task dispatch to Hermes.
- Wallet nonce/signature verification.
- Audit and anti-cheat events.

### Persistence
Supabase Postgres is the proposed production persistence layer, but no game database project is currently selected. Do not reuse the ODIN project. Provision a dedicated project only after cost/region/ownership approval.
- RLS on all exposed tables.
- Server-only write paths for ledger, inventory, mining and settlement.
- No service-role key in Godot or browser clients.
- Use SQL transactions for trade settlement and inventory changes.
- Realtime is for notifications/presence, never the source of truth for balances.

### Agency integration
- Hermes receives a typed job envelope with guild ID, mission ID, requested skill, budget, deadline and allowed tools.
- SecBrain stores approved knowledge/evidence, not wallet secrets.
- Dell worker executes sandboxed code tasks.
- MCP/skills are allowlisted per task. Agent actions have quotas and human approval gates.
- QA returns test evidence before rewards or marketable output are released.

## 7. Proposed API contract

All write commands require authenticated player, authorization, idempotency key and server-side validation.

- `GET /game/v1/bootstrap`: profile, guild, resources, agent roster, unlocked areas.
- `POST /game/v1/guilds`: create guild.
- `POST /game/v1/mining/extract`: extract from a node.
- `POST /game/v1/production/refine`: execute a recipe.
- `POST /game/v1/market/listings`: create listing.
- `POST /game/v1/market/trades/:id/accept`: accept a trade.
- `GET /game/v1/ledger`: read player's authorized ledger.
- `POST /game/v1/agents/tasks`: request a task; server dispatches through Hermes.
- `POST /game/v1/wallet/nonce`: issue single-use nonce.
- `POST /game/v1/wallet/verify`: verify signature and bind address.

## 8. Security and abuse controls

- Server-authoritative game state; client never chooses reward quantities or final prices.
- RLS + ownership checks.
- Rate limits, cooldowns, idempotency and replay protection.
- Append-only ledger; corrections use compensating entries.
- Wallet signature nonce is single-use, short-lived and domain-bound.
- No private keys, seed phrases or custodial wallet in MVP.
- Marketplace anti-wash-trading rules and suspicious-trade review.
- Agent tool permissions and spend limits enforced server-side.
- Admin actions audited.
- Backups and restore drills before public economy launch.

## 9. MVP acceptance criteria

1. Godot project opens and runs from this directory.
2. Player moves on an isometric yard and camera framing is readable.
3. At least one mining node can be interacted with.
4. Mining decrements node stock and increments demo inventory exactly once per interaction.
5. HUD displays resources and event feedback.
6. Seven agent archetypes load from data.
7. Demo market calculates net proceeds transparently.
8. Repeated request with same idempotency key cannot duplicate a reward/trade.
9. Automated tests cover economy calculations and ledger invariants before backend release.
10. Wallet and real blockchain actions remain disabled until separately approved.

## 10. Out of scope for Module 1

Full multiplayer, real-money mining, proof-of-work, yield farming, token launch, public NFT minting, autonomous wallet signing, advanced combat, procedural world streaming and all 25 live agents executing concurrently.
