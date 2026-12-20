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
