# Skills requeridas — Swarm Mining M1

Cada skill se versionará y tendrá instrucciones, entradas, salidas, permisos, límites y pruebas. No asumir que una skill existe solo porque se encuentre en esta lista.

| Skill | Entrada | Salida verificable | Permiso |
|---|---|---|---|
| game-design | brief, balance config | misión y reglas | lectura/escritura de diseño |
| godot-development | escena, issue | cambios de código y tests | repo de juego |
| isometric-world | tiles, coordenadas | mapa y navegación | assets del juego |
| dungeon-generation | seed, reglas | layout reproducible | mundo de juego |
| excavation-simulation | celda, herramienta | drops y coste calculado | simulación; sin saldo |
| swarm-orchestration | tareas y agentes | plan y estados | delegación acotada |
| agent-integration | agent contract | adapter y eventos | API interna |
| resource-economy | precios y costes | simulación de balance | solo lectura/config aprobada |
| crafting-system | receta e inventario | job de fabricación | ejecución limitada |
| market-operations | orden de mercado | propuesta de orden | no liquidar por sí sola |
| supabase-game-backend | modelo y políticas | migración, RLS y pruebas | proyecto exclusivo |
| wallet-auth | nonce y firma | dirección verificada | sin custodia |
| smart-contract-review | código y threat model | hallazgos y tests | nunca desplegar |
| game-qa | build y casos | informe reproducible | pruebas |
| anti-cheat | eventos y reglas | alertas explicables | no sancionar sin política |
| devops-release | artefactos y checklist | build firmado | despliegue aprobado |

## Reglas para agentes
- Los agentes no modifican balances ni ledger directamente.
- El backend vuelve a validar toda salida de agentes.
- Las skills no reciben claves privadas, seed phrases ni secretos.
- Cualquier acción externa, pago o transacción on-chain requiere aprobación explícita.
- Cada ejecución produce correlation ID, logs redactados y evidencia de aceptación.
