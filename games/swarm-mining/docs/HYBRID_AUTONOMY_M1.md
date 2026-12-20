# M1 — Hybrid autonomy and balanced risk policy

**Approved configuration:** `autonomy=hybrid`, `risk=balanced`.

## Operating model
The player defines an objective and authorizes a bounded task. The scheduler may dispatch it to a suitable Guild agent while the player is offline, but only within server-side policy. Agents cannot invent objectives, expand budgets, change policy or initiate external actions.

### Hybrid autonomy
- Player approval is required to create or materially change an objective.
- Agents may execute allowlisted tasks: explore, excavate, refine, craft, deliver and quality-check.
- Tasks can be paused, cancelled or resumed by the player.
- Offline execution is capped at 8 hours per approved task window.
- Market orders remain disabled for autonomous execution by default; player approval is required.
- External actions, wallet signing, blockchain transactions and third-party API actions remain disabled.

### Balanced risk limits (M1 defaults)
| Control | Limit |
|---|---:|
| Concurrent tasks per Guild | 3 |
| Virtual GOLD spend per task | 10 |
| Virtual GOLD budget per Guild/day | 20 |
| ENERGY consumption per Guild/day | 30 |
| Offline execution window | 8 hours |
| Autonomous market orders | Disabled |
| External actions / on-chain transfers | Disabled |

These are hard caps, not targets. A task must stop or pause when a budget is exhausted, its objective cannot be completed within the cap, the Guild loses required resources, or a safety check fails. Unused budgets are not converted into earnings.

## Agent responsibilities
- **Scout:** exploration and node discovery; no spending authority.
- **Miner:** excavation within the task's energy budget.
- **Alchemist:** refinement/crafting from available inventory only.
- **Guardian:** validates task preconditions; cannot approve its own exceptions.
- **Merchant:** prepares market recommendations; cannot publish/accept orders without player approval.
- **QA:** verifies result, ledger consistency and task completion.

## Required server invariants
1. Only a Guild owner may submit an objective or change its policy.
2. The API, not Godot, is authoritative for budgets, task status and resource balances.
3. Every task has a unique idempotency key and immutable audit trail.
4. Concurrent dispatch must claim a task atomically; duplicate workers cannot execute it twice.
5. Each resource debit and task transition must commit in one database transaction.
6. A task cannot increase its own budget or switch risk policy.
7. Failure, timeout or cancellation must not mint resources; compensating ledger entries are required for reversals.
8. No private keys, seed phrases or signing requests are ever sent to game agents.

## Implementation status
Migration `007_hybrid_autonomy_policy.sql` adds per-Guild settings and a durable task queue. Defaults are `hybrid` + `balanced`. The migration is not applied to a Supabase project yet. The dispatcher, atomic task-claim RPC, task-creation API and Godot controls remain to be implemented; these tables alone do not make offline execution live.

## Acceptance checks
- New Guild has one settings row with hybrid/balanced defaults.
- Values above every cap are rejected by database constraints.
- Only the owning Guild can read its settings/tasks through authenticated policies.
- Service role is the only role granted task/settings mutation privileges.
- Replaying a task idempotency key cannot create a second task.
- Two workers claiming the same queued task cannot both succeed.
- Market and external actions stay disabled unless separately approved in a future release.
