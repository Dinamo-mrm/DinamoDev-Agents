# Economía M1 — DinamoDev Swarm Mining

## Objetivo
Construir una economía híbrida en dos capas separadas:
1. **Economía interna del juego:** recursos, inventario, crafting, órdenes, intercambios y tesorería virtual. Es autoritativa en el servidor y no representa dinero real.
2. **Capa blockchain opcional:** vinculación MetaMask mediante firma de mensaje. No se emiten tokens ni se permiten depósitos/retiros en M1. La red productiva permanece sin decidir.

## Flujo de intercambio M1
1. Una Guild extrae un recurso y lo recibe en su inventario.
2. El jugador publica una orden de venta; el backend reserva el recurso restándolo del inventario disponible.
3. Otra Guild acepta la orden con oro virtual suficiente.
4. La liquidación se ejecuta en una única transacción SQL.
5. El comprador recibe el recurso; el vendedor recibe el 98% del importe; el 2% se elimina como comisión/sumidero económico.
6. El ledger registra todos los movimientos. Las operaciones usan claves idempotentes.

## Balance inicial propuesto
- Capital inicial: 100 de oro virtual por Guild.
- Comisión por intercambio: 2%.
- Recursos vendibles iniciales: piedra, hierro, cristal y esencia.
- Energía: no vendible.
- Oro: moneda interna; no canjeable por dinero real en M1.

Estos valores son configuración inicial para playtesting, no promesa de rendimiento.

## Ingresos pasivos — alcance honesto
M1 no promete rendimiento garantizado ni genera dinero real. El primer mecanismo de ingreso semipasivo será publicar órdenes de venta: una vez reservada la mercancía, otro jugador o un comprador NPC puede aceptar la oferta mientras el jugador no está conectado. El backend liquidará la orden al cumplirse las condiciones. El NPC market-maker es una fase posterior y deberá tener presupuesto finito, límites por hora, precios con bandas y auditoría anti-exploit.

## Invariantes
- Nunca permitir saldo negativo.
- Nunca aceptar auto-compra de una Guild.
- Nunca aceptar una orden cerrada o ya liquidada.
- La reserva de recursos y la liquidación son atómicas.
- El cliente y los agentes no escriben inventario ni ledger directamente.
- Reintentar la misma clave idempotente no duplica el efecto.
- La comisión se contabiliza explícitamente.
- Correcciones contables se hacen con movimientos compensatorios, nunca editando el ledger.

## Criterios de aceptación
- Una Guild recién creada recibe 100 oro y seis agentes iniciales.
- Publicar una venta reserva la cantidad exacta.
- Una venta sin inventario suficiente se rechaza.
- Una Guild no puede comprar su propia orden.
- Una compra sin oro suficiente se rechaza.
- Una aceptación concurrente solo liquida una vez.
- La misma clave idempotente devuelve el resultado previo.
- El inventario y el ledger cuadran después de cada operación.
- Los recursos y oro permanecen virtuales, no transferibles fuera del juego.
