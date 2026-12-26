# Swarm Mining Game API

Servicio independiente. No modifica ni reutiliza el servidor principal de DinamoDev Agents.

## Requisitos
- Node.js 22 LTS o superior.
- Proyecto Supabase exclusivo para Swarm Mining.
- Migraciones del directorio `../supabase/migrations` revisadas y aplicadas.
- Variables de entorno copiadas desde `.env.example` a un archivo local no versionado.

## Ejecutar
```bash
npm install
npm run dev
```

Health check: `GET http://localhost:3010/health`.

## Seguridad
- Validación de JWT con Supabase Auth `getUser`.
- Service role exclusivamente en servidor.
- CORS restringido por `CORS_ORIGIN`.
- No se acepta que el cliente actualice saldos.
- Las mutaciones de recursos deben usar RPC transaccionales e idempotencia.
- No activar endpoints de blockchain hasta completar la revisión de seguridad.

## Alchemist (M1)
- Las tareas `refine` y `craft` se ejecutan mediante `game.execute_agent_refine`, protegida por el lease del worker.
- Receta inicial: `crystal_essence` (2 crystal + 1 iron + 2 energy por lote → 1 essence).
- Consumo de ingredientes, energía, producción de inventario y asientos de ledger ocurren en una única transacción SQL.
- Payload: `objective.recipeCode` (opcional; por defecto `crystal_essence`) y `objective.batches` (opcional; por defecto 1, máximo 1000 y 4 decimales). El presupuesto de energía debe cubrir 2 unidades por lote.
- El Merchant NPC puede comprar órdenes de venta mediante una tesorería virtual limitada: 10.000 GOLD de saldo inicial y 500 GOLD de gasto diario. Comisión 2%; no genera dinero real ni ejecuta retiros.

## Estado de implementación
Implementación inicial de health, creación/consulta de Guild, inventario, excavación y mercado. Los endpoints requieren aplicar las migraciones y validar la base de datos antes de considerarse operativos.

## Economía M1
- La Guild recibe 100 de oro virtual y 100 de energía inicial tras aplicar la migración 006.
- La excavación consume 5 de energía y exige la herramienta inicial `pickaxe_e`.
- Las órdenes de venta reservan recursos al publicarse.
- La aceptación de una orden transfiere el recurso y el oro virtual de forma atómica.
- Comisión de mercado inicial: 2%, registrada en el ledger global de economía como sumidero.
- La API expone `GET /v1/market/orders`, `POST /v1/market/orders` y `POST /v1/market/orders/:orderId/accept`.
- Solo se implementan órdenes de venta en esta fase; no se habilitan retiros, depósitos ni pagos reales.
- El contrato OpenAPI documenta únicamente las rutas implementadas. La vinculación MetaMask se mantiene como trabajo posterior.

## Orden de migraciones
Aplicar una sola vez y en este orden, en un proyecto Supabase exclusivo:
1. `001_swarm_mining_core.sql`
2. `002_excavation_rpc.sql`
3. `003_service_role_grants.sql`
4. `004_guild_onboarding_rpc.sql`
5. `005_market_economy.sql`
6. `006_excavation_energy_balance.sql`
7. `007_hybrid_autonomy_policy.sql`
8. `008_worker_leases.sql`
9. `009_agent_excavation_execution.sql`
10. `010_task_budget_release.sql`
11. `011_agent_exploration.sql`
12. `012_agent_refining.sql`
13. `013_npc_merchant.sql`
14. `014_dungeon_engine.sql`
15. `015_dungeon_combat_engine.sql`
15. `015_dungeon_combat.sql`

El antiguo borrador `0001_swarm_mining_core.sql` fue retirado de esta rama porque creaba un modelo paralelo en `public.game_*`, incompatible con el esquema vigente `game.*`.

## Configuración Supabase
- Exponer el esquema `game` en API Settings → Exposed schemas para las llamadas PostgREST del backend.
- Confirmar `USAGE` de `service_role` sobre `game` (migración 003).
- Nunca incluir `SUPABASE_SERVICE_ROLE_KEY` en Godot, navegador, repositorio ni variables `VITE_*`.
- Configurar `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `PORT` y `CORS_ORIGIN` en el entorno del servidor.
- Ejecutar `npm run typecheck` y `npm run build` antes de desplegar.

## Limitaciones conocidas
- El listado del mercado es público para jugadores autenticados; las mutaciones verifican la propiedad de la Guild en RPC.
- Merchant NPC tiene compra bajo demanda por endpoint; no hay todavía compras automáticas en segundo plano ni worker desplegado de forma continua.
- La vinculación MetaMask, la cadena blockchain y cualquier activo on-chain quedan fuera de M1.
- No declarar el servicio listo para producción hasta pasar pruebas de integración y concurrencia contra una base de staging.


## Dungeon Combat Engine (M1)
- La migración 015 crea estado de combate por expedición y un historial append-only de turnos.
- El trigger de encuentros inicializa HP de enemigo y grupo usando rangos de agentes y dungeon.
- Endpoint: `POST /v1/dungeons/expeditions/:expeditionId/combat/turn`; requiere Bearer JWT y `Idempotency-Key` de 16–128 caracteres.
- Acciones: `attack`, `defend`, `skill`. Skill está disponible cada tres turnos; el daño y las represalias se calculan exclusivamente en SQL.
- Victoria: liquida una recompensa de hierro (rangos E–B) o cristal (A–S) en inventario y ledger, marca el encuentro derrotado y libera los agentes.
- Derrota: cierra la expedición y libera los agentes sin recompensa.
- Repetir una clave idempotente devuelve el resultado previo sin aplicar daño dos veces.
- No se ha aplicado ni probado la migración 015 en Supabase staging. Falta prueba real de SQL, balance de daño, worker offline y progresión/loot avanzado.

## Dungeon Engine (M1)
- La migración 014 crea expediciones, encuentros y RPC transaccionales de inicio/resolución.
- Inicio: `POST /v1/dungeons/expeditions`, con `guildId`, `dungeonCode`, `dungeonRank`, 1–4 `agentIds` y cabecera `Idempotency-Key`.
- Coste: 5 ENERGY por agente. Los agentes deben pertenecer a la Guild y estar idle; pasan a working durante la expedición.
- Resolución: `POST /v1/dungeons/expeditions/:expeditionId/resolve`. Se habilita después de 60 segundos y calcula el resultado en SQL; no acepta recompensas ni resultados del cliente.
- Recompensa inicial: hierro para rangos E–B y cristal para A–S. La cantidad depende del rango y tamaño del grupo. El resultado y los movimientos quedan en inventario y ledger.
- Historial: `GET /v1/dungeons/expeditions?guildId=...`.
- La resolución es idempotente y la API limita el acceso al propietario de la Guild.
- Limitación: resolución bajo demanda; combate por turnos, habilidades, jefes avanzados, loot tables configurables y worker automático quedan para la siguiente iteración.
- No se ha aplicado ni probado esta migración contra Supabase staging.


## Dungeon Combat (M1)
- La migración 015 añade estado de combate y eventos por turno, con HP de grupo y guardián.
- Endpoint: `POST /v1/dungeons/expeditions/:expeditionId/combat/turn`; acciones permitidas: `attack`, `defend`, `skill`.
- El servidor deriva el daño del rango de agentes y de la mazmorra. El cliente solo elige la acción; no envía daño, HP ni recompensas.
- El combate termina al derrotar al guardián, al caer el grupo o al alcanzar 12 turnos. La recompensa se acredita una sola vez en inventario y ledger.
- La antigua ruta `/resolve` devuelve `409 combat_turns_required`; debe usarse el endpoint de turnos para resolver expediciones.
- Estado actual: un guardián por expedición, sin habilidades equipables, estados alterados ni múltiples fases de jefe. Requiere pruebas SQL de integración antes de staging/producción.

## Autonomía M1 aprobada
- Modo: **híbrido**; riesgo: **equilibrado**.
- La migración 007 crea la configuración por Guild y la cola durable de tareas.
- Límites iniciales: 3 tareas concurrentes, 10 GOLD por tarea, 20 GOLD/día, 30 ENERGY/día y 8 horas offline por ventana.
- Las órdenes de mercado autónomas y acciones externas permanecen deshabilitadas.
- La API permite crear, listar, pausar, reanudar y cancelar tareas autorizadas. La RPC `claim_next_agent_task` reserva una tarea de forma atómica y asigna un agente disponible por rol; `finish_agent_task` registra su resultado y libera al agente.
- La migración 008 añade leases de 60 segundos, heartbeats cada 20 segundos, fencing por `worker_id` y recuperación de tareas vencidas. Los intentos están limitados a 3; al agotarlos, la tarea pasa a `failed` y el agente se libera. También expira tareas en cola fuera de la ventana offline configurada.
- Existe `src/worker.ts` como consumidor persistente de la cola, con apagado ordenado, polling, reclamación atómica, heartbeat y finalización protegida por el lease. Ejecutar con `npm run worker`.
- La excavación dispone de un flujo real para tareas `excavate`: `execute_agent_excavation` valida lease, nodo y presupuesto mínimo de 5 ENERGY, y delega en `excavate_node` con clave idempotente derivada del ID de tarea.
- La exploración dispone de un flujo real para tareas `explore`: `execute_agent_exploration` valida el lease y registra descubrimientos por Guild en `guild_discoveries`. El objetivo acepta `mapCode`, `centerX`, `centerY` y `radius` (1–10); por defecto explora `island_e_01` alrededor de la celda (7,7) con radio 5. Los descubrimientos previos no se duplican. `GET /v1/guilds/:guildId/state` devuelve también los IDs de nodos descubiertos.
- Refinado está implementado mediante la migración 012. `craft` reutiliza por ahora la misma RPC de refinado; entrega y QA continúan en simulación. No hay operaciones MetaMask, blockchain ni pagos reales.
- Merchant NPC está implementado mediante migración 013 y endpoint `POST /v1/market/orders/:orderId/accept-npc`. Compra órdenes de venta publicadas por la Guild, con tesorería virtual inicial de 10.000 GOLD, límite de gasto de 500 GOLD por día y comisión del 2%.
- La migración 010 libera las reservas GOLD/ENERGY de tareas `failed` o `cancelled` si aún no hubo una mutación de juego. Una extracción ya confirmada marca el presupuesto como consumido y no se reembolsa aunque el worker pierda el lease antes de finalizar la tarea.
- Pendiente: validar concurrencia y ejecutar pruebas de integración contra Supabase staging.
