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

## Estado de implementación
Scaffold inicial: health, creación/consulta de Guild, inventario y endpoint de excavación que requiere la función SQL `game.excavate_node`. El endpoint de excavación no se considera operativo hasta aplicar y probar la migración RPC correspondiente.

## Economía M1
- La Guild recibe 100 de oro virtual y 100 de energía inicial tras aplicar la migración 006.
- La excavación consume 5 de energía y exige la herramienta inicial `pickaxe_e`.
- Las órdenes de venta reservan recursos al publicarse.
- La aceptación de una orden transfiere el recurso y el oro virtual de forma atómica.
- Comisión de mercado inicial: 2%, quemada como sumidero de balance.
- La API expone `GET /v1/market/orders`, `POST /v1/market/orders` y `POST /v1/market/orders/:orderId/accept`.
- Solo se implementan órdenes de venta en esta fase; no se habilitan retiros, depósitos ni pagos reales.
- El contrato OpenAPI documenta únicamente las rutas implementadas. La vinculación MetaMask se mantiene como trabajo posterior.
