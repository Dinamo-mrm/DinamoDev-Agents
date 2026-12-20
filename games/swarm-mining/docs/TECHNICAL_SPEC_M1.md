# Especificación técnica — DinamoDev Swarm Mining M1

**Estado:** aprobado para construcción del MVP  
**Versión:** 0.1.0  
**Tema:** fantasía oscura de cazadores y mazmorras + colonia de abejas/hormigas + minería de recursos + Guild tecnológica. Inspiración de género; personajes, nombres, mapas y arte originales.

## 1. Decisiones aprobadas

| Decisión | Valor |
|---|---|
| Wallet | MetaMask, opcional |
| Economía | Híbrida: ledger interno primero; blockchain después |
| Cámara | Isométrica 2.5D |
| Motor | Godot 4.x, GDScript |
| Backend | API independiente de juego |
| Datos | Supabase PostgreSQL en proyecto exclusivo |
| Orquestación IA | Hermes vía adaptador, no acoplada al motor |
| Memoria | SecBrain vía adaptador de lectura/escritura autorizada |
| Ejecución | Dell Worker / cola de tareas |
| Red blockchain | No elegida; comparar Base, Polygon y Solana con criterios medibles |

Godot 4.x es la línea de motor seleccionada. Fijar la versión exacta del editor/export templates en CI al iniciar el cliente para evitar diferencias entre equipos.

## 2. Visión del módulo

El jugador despierta como Master y funda una Guild en una fortaleza construida sobre una isla. La fortaleza conserva el lenguaje espacial del mapa adjunto: puente de acceso, murallas, patio central, habitaciones laterales, torres, río y bosque. Bajo el patio se habilita una mina excavable y la primera mazmorra de rango E.

La estética combina fantasía oscura, arquitectura de fortaleza, iluminación mágica azul/verde/dorada y lectura visual clara de simulador de gestión. No reutilizar personajes, logotipos, nombres propios ni recursos visuales de Solo Leveling.

## 3. Bucle principal

Explorar → descubrir nodo → asignar agentes → excavar → extraer → transportar → refinar → fabricar → publicar oferta → intercambiar → liquidar → reinvertir.

La producción pasiva solo ocurre en el servidor, con límites de capacidad, mantenimiento, almacenamiento y demanda. El jugador ve ingresos netos históricos; no se prometen rendimientos.

## 4. Alcance funcional M1

### Incluido
- Perfil y creación de una Guild por jugador.
- Mapa isométrico de fortaleza-isla con puente, patio, 6 salas iniciales y entrada a mina.
- Movimiento básico, interacción contextual y cámara con zoom limitado.
- Mina de rango E con nodos de roca, hierro y cristal.
- Excavación por celdas; herramienta, dureza, energía y tiempo de trabajo.
- Seis roles de agente: Scout, Miner, Alchemist, Guardian, Merchant y QA. Hermes es coordinador externo, no un NPC que suplanta el servicio real.
- Asignación de tareas con estados queued/running/blocked/completed/failed.
- Inventario, refinamiento, recetas iniciales y mercado P2P interno.
- Ledger append-only, idempotencia y vista de tesorería.
- MetaMask: conectar y firmar un nonce de autenticación; sin pedir ni almacenar secretos.
- Modo simulación local sin llamadas LLM ni gasto de API.

### Fuera de alcance M1
- Minería real de criptomonedas, staking, yield farming o promesas de rentabilidad.
- Token negociable, NFT con valor, puente cross-chain o custodia.
- Combate complejo, PvP, guild wars y mazmorras generadas infinitamente.
- Acciones autónomas de agentes con permisos de gasto o firma.
- Monetización con dinero real antes de revisión legal, fiscal, de seguridad y de contratos.

## 5. Mapa y salas

| Zona | Uso M1 |
|---|---|
| Puente / portón | Entrada, onboarding y control |
| Patio central | Hub, estado de Guild y tablero de misiones |
| Salón de mando | Master, Hermes y planificación |
| Taller | Refinamiento y fabricación |
| Almacén | Inventario y capacidad |
| Laboratorio | Skills, investigación y recetas |
| Enfermería / QA | Recuperación de agentes y validación |
| Torre de guardia | Seguridad y alertas |
| Mina E | Excavación y recolección |
| Bosque y río | Ambientación y nodos de recursos futuros |

## 6. Modelo de agentes

Cada agente tiene `agent_id`, rol, rango por habilidad, stamina/capacidad simulada, estado, skills, herramientas permitidas y registro de acciones. Los rangos E–S se calculan por métricas verificables y son específicos por skill.

| Rol | Skill principal | Acción M1 |
|---|---|---|
| Scout | exploration | Revelar nodos y estimar riesgo |
| Miner | excavation | Extraer recursos autorizados |
| Alchemist | crafting | Refinar y fabricar |
| Guardian | security | Revisar permisos y eventos |
| Merchant | market-ops | Crear y cerrar ofertas |
| QA | validation | Verificar resultado antes de liquidar |

Hermes recibe una tarea estructurada con objetivo, presupuesto máximo, permisos, timeout y criterios de aceptación. Los agentes no pueden alterar el ledger ni firmar transacciones. El resultado vuelve como evidencia; el backend valida y registra el efecto económico.

## 7. Recursos y economía inicial

Recursos virtuales: piedra, hierro, cristal, esencia y energía. Moneda interna: oro (unidad contable del juego, sin equivalencia monetaria implícita).

Reglas:
- Toda mutación de inventario genera un evento contable.
- Una operación usa una clave de idempotencia única.
- La liquidación es atómica en el backend.
- El cliente nunca calcula ni escribe el saldo autoritativo.
- Los precios de mercado son configurables; no se fija conversión a COP/USD.
- Mostrar ventas brutas, costes, comisiones, reservas e ingreso neto por separado.
- Los intercambios entre cuentas propias y operaciones circulares no generan recompensa.
- Aplicar límites diarios, detección de abuso y pausa administrativa.

Fórmula: ingreso neto = ventas + comisiones elegibles + contratos completados − costes − comisiones − reservas.

## 8. Arquitectura

```
Godot Client
  └── HTTPS / WebSocket
      └── Game API (Node.js/TypeScript, servicio separado)
          ├── Auth adapter (Supabase Auth)
          ├── Game domain (guild, inventory, mining, crafting, market)
          ├── Ledger / idempotency
          ├── Agent adapter ── Hermes
          │                   ├── SecBrain (memoria autorizada)
          │                   └── Dell Worker (ejecución)
          ├── Wallet adapter ── MetaMask / SIWE-like nonce flow
          └── Supabase PostgreSQL (proyecto independiente)
```

Godot no contiene service-role keys, claves privadas, seed phrases ni credenciales de proveedores. El backend valida identidad, propiedad, límites y estado antes de cualquier mutación. WebSocket sirve para eventos visuales; las transacciones críticas se confirman por HTTPS con idempotencia.

## 9. Contratos API mínimos

- `POST /v1/guilds` crear Guild.
- `GET /v1/guilds/:id/state` snapshot de Guild.
- `GET /v1/world/map/:mapId` mapa y celdas visibles.
- `POST /v1/mining/nodes/:id/excavate` solicitar excavación.
- `POST /v1/agents/:id/tasks` asignar tarea autorizada.
- `GET /v1/inventory` inventario del jugador.
- `POST /v1/crafting/jobs` iniciar receta.
- `POST /v1/market/orders` publicar oferta.
- `POST /v1/market/orders/:id/accept` aceptar intercambio.
- `GET /v1/treasury/summary` resumen financiero.
- `POST /v1/wallet/nonce` emitir nonce temporal.
- `POST /v1/wallet/verify` verificar firma y asociar dirección.
- `GET /health` salud del servicio.

Todas las operaciones mutables requieren JWT válido, comprobación de ownership, rate limit e `Idempotency-Key`. No exponer una ruta de cliente que permita acreditar oro o recursos arbitrariamente.

## 10. Wallet y blockchain

MetaMask se conecta desde el cliente compatible. La dirección se verifica mediante firma de un mensaje con dominio, chainId, nonce, expiración y propósito. El nonce se consume una sola vez. Guardar solo dirección pública, red y fecha de verificación.

La red queda pendiente. Evaluar Base, Polygon y Solana según: soporte de MetaMask, coste previsible, finalización, tooling, liquidez, seguridad, disponibilidad regional y facilidad de auditoría. Si el producto conserva MetaMask como wallet obligatoria, priorizar redes EVM; Solana solo si se acepta cambiar el requisito o usar una estrategia multi-wallet.

Fase inicial: testnet y transacciones deshabilitadas por feature flag. Nunca custodiar claves. No desplegar contratos hasta revisión externa, pruebas y aprobación explícita.

## 11. Seguridad y privacidad

- RLS habilitado en todas las tablas expuestas; esquema de juego privado cuando sea posible.
- Service role solo en backend y secretos fuera del repositorio.
- Ledger de solo inserción para roles de aplicación; correcciones mediante asientos compensatorios.
- Validación server-side de precios, inventario, capacidad y permisos.
- Nonces anti-replay, expiración, rate limits y protección contra bots.
- Registro de auditoría para operaciones de mercado y agentes.
- Agentes con mínimo privilegio; aprobación humana para acciones externas, pagos y blockchain.
- No almacenar prompts con datos sensibles ni credenciales en SecBrain.
- Simulación local sin wallet ni servicios externos.

## 12. Criterios de aceptación M1

1. Un usuario puede registrarse, iniciar sesión y crear una Guild.
2. El mapa carga y se recorre sin errores críticos.
3. La mina E permite excavar celdas y revelar recursos.
4. Seis roles completan tareas de simulación y registran eventos.
5. La extracción y fabricación persisten al reiniciar sesión.
6. El inventario no puede quedar negativo ni duplicarse con solicitudes repetidas.
7. Un intercambio válido debita y acredita en una transacción atómica.
8. Un intercambio fallido no modifica saldos.
9. La tesorería muestra bruto, coste, comisión, reserva y neto.
10. MetaMask puede vincularse mediante firma de nonce; desconexión y revocación funcionan.
11. Sin red blockchain seleccionada, no se envían transacciones on-chain.
12. No se exponen secretos en cliente, logs ni repositorio.
13. QA automatizado cubre economía, ownership, idempotencia y permisos.

## 13. Fases de entrega

- F0: scaffolding Godot + contrato de API + entorno de desarrollo.
- F1: fortaleza isométrica navegable.
- F2: mina excavable y recursos.
- F3: agentes simulados y adaptador Hermes.
- F4: inventario, recetas y mercado interno.
- F5: Supabase aislado, auth, RLS y ledger.
- F6: MetaMask nonce verification en testnet, feature-flagged.
- F7: QA, seguridad, rendimiento y empaquetado.

No marcar M1 como terminado hasta cumplir los 13 criterios de aceptación.
