# NPC Market Engine — Diseño de autonomía M1

## Objetivo
Permitir que las Guild obtengan ingresos virtuales por ventas mientras el jugador está desconectado, sin convertir el oro del juego en dinero real.

## Modos de mercado
- P2P: una Guild publica una orden y otra Guild la acepta.
- NPC demand buyer: comprador controlado por servidor, limitado por un presupuesto virtual diario.
- NPC supply vendor: vende recursos de iniciación a precios parametrizados; no crea oro.
- Market steward: publica precios de referencia, detecta anomalías y no puede alterar ledger ni inventarios directamente.

## Política NPC M1 (propuesta, desactivada por defecto)
- Presupuesto NPC por ciclo: 500 GOLD virtuales.
- Máximo por Guild y ciclo: 100 GOLD.
- Máximo de 3 compras por Guild por ciclo.
- Compra solo recursos de la lista permitida: stone, iron, crystal, essence.
- Precio de compra: mínimo entre el precio de referencia y el precio de la orden.
- Solo órdenes abiertas, no expiradas y con cantidad disponible.
- Comisión del mercado: 2% aplicada por la función de liquidación.
- No comprar al mismo NPC/Guild repetidamente para fabricar volumen.
- No ejecutar compras si el presupuesto del ciclo está agotado.

Los números son valores iniciales para pruebas de balance, no rendimientos prometidos. La economía NPC debe financiarse con una reserva virtual finita; nunca debe acuñar oro ilimitado.

## Ejecución offline
Un worker confiable ejecutará ciclos programados:
1. Seleccionar órdenes elegibles con bloqueo transaccional.
2. Comprobar presupuesto, límites y precio.
3. Solicitar la liquidación mediante RPC atómica.
4. Registrar la ejecución, presupuesto consumido y motivo.
5. Reintentar con idempotencia ante fallos.
6. Alertar a QA si detecta diferencias entre inventario, orden y ledger.

## Seguridad
- El cliente nunca invoca el motor NPC con privilegios.
- No usar service role en Godot ni en el navegador.
- El worker usa credencial de servidor desde secret manager.
- Cada ciclo debe ser idempotente.
- Límites por Guild, ciclo y recurso.
- No crear oro desde una compra NPC sin débito de una tesorería NPC existente.
- Toda operación tiene referencia auditable.

## Criterios de aceptación
- El worker no compra órdenes vencidas ni cerradas.
- No excede presupuesto global ni límite por Guild.
- Dos workers concurrentes no liquidan la misma orden dos veces.
- Las ventas offline se liquidan una sola vez.
- El saldo del tesoro NPC disminuye exactamente por el importe bruto.
- La suma de movimientos del ledger coincide con los cambios de inventario.
- La funcionalidad permanece desactivada hasta completar pruebas SQL y de concurrencia.
