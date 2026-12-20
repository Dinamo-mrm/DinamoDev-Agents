# DinamoDev Swarm Mining — Module 1

**Codename:** The Awakening of the Guild  
**Status:** MVP scaffold  
**Engine:** Godot 4.x (GDScript)  
**View:** Isometric 2.5D  
**Economy:** Hybrid, with an internal ledger first and optional MetaMask/Web3 adapter later.

## Run locally

1. Install the current stable Godot 4.x editor.
2. Import this folder as a project (select `project.godot`).
3. Press F6/F5 or Run Project.

The current scaffold is an offline vertical slice: walk around a small isometric guild yard, interact with a mine node, and collect test ore. It does not connect to a wallet, blockchain, production API, or live agent.

## Module 1 playable loop

Explore guild grounds → mine ore → refine/sell through the internal market → record a ledger event → upgrade guild facilities and unlock the next dungeon tier.

## Scope boundary

- In scope: movement, isometric map prototype, mining interaction, mock resources, seven agent-role definitions, local demo economy, HUD and acceptance criteria.
- Later: multiplayer, procedural cave destruction, combat, persistent Supabase backend, Hermes task execution, MetaMask signatures, smart contracts and real-value settlement.
- No proof-of-work mining, token promises, guaranteed returns, or automatic wallet transfers.
# DinamoDev Swarm Mining

Módulo de juego independiente del runtime principal de DinamoDev Agents.

## Estado
- Diseño M1 aprobado: wallet MetaMask opcional, economía híbrida, cámara isométrica 2.5D.
- Motor seleccionado: Godot 4.x (GDScript).
- Blockchain: pendiente de evaluación; no se ejecutan transacciones reales.
- Backend: API de juego separada, integrada con Hermes mediante adaptador.
- Persistencia prevista: proyecto Supabase exclusivo del juego.

## Alcance jugable M1
1. Crear jugador y Guild.
2. Recorrer la fortaleza-isla inspirada en el mapa aportado.
3. Explorar y excavar una mina E.
4. Asignar agentes explorador, minero, alquimista, guardián, comerciante y QA.
5. Extraer, refinar y fabricar recursos virtuales.
6. Publicar y completar intercambios internos.
7. Consultar tesorería, historial y producción.
8. Vincular MetaMask mediante firma de mensaje, nunca mediante seed phrase o clave privada.

## Carpetas
- `docs/TECHNICAL_SPEC_M1.md`: arquitectura, mecánicas, APIs y criterios de aceptación.
- `godot/`: proyecto cliente Godot.
- `supabase/migrations/`: esquema inicial propuesto; no aplicado a ningún proyecto.
- `skills/`: contratos de habilidades requeridas por el juego.

## Seguridad y economía
La economía interna usa un ledger autoritativo del servidor. El cliente no modifica saldos. Los activos on-chain quedan deshabilitados hasta elegir red, auditar contratos y aprobar una puesta en producción. No hay minería real de criptomonedas ni rentabilidad garantizada.

## Próximo paso
Crear un proyecto Supabase independiente para Swarm Mining, aplicar la migración tras revisión, y desarrollar el primer vertical slice en Godot.
