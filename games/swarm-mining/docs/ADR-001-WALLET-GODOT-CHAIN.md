# ADR-001 — MetaMask bridge y selección inicial de red

**Estado:** propuesta técnica para pruebas; mainnet no aprobada.

## Contexto
El cliente principal es Godot, no una aplicación web. La API de extensión `window.ethereum` no está disponible de forma nativa en un ejecutable Godot de escritorio. Por ello, no se debe implementar una llamada directa a MetaMask desde GDScript suponiendo que existe un navegador embebido.

## Decisión de integración
- Mantener MetaMask como wallet objetivo del jugador.
- Usar un puente de conexión compatible con WalletConnect / MetaMask Connect o una página companion HTTPS que abra la wallet y devuelva al juego un resultado firmado.
- El juego solicita al backend un nonce de un solo uso.
- La wallet firma un mensaje que incluya dominio, address, chainId, nonce, issued-at y expiración.
- El backend verifica la firma, consume el nonce y vincula únicamente la dirección pública.
- No guardar seed phrase, private key ni secretos de wallet.
- Para Godot, transportar el resultado mediante deep link/callback validado o polling de sesión temporal; nunca aceptar una dirección reportada por el cliente sin verificar firma.

## Red de pruebas recomendada
**Base Sepolia** como primera candidata para el prototipo:
- EVM compatible con MetaMask.
- Chain ID decimal: `84532` (hex `0x14a34`).
- RPC público de test: `https://sepolia.base.org`.
- Explorador: `https://sepolia-explorer.base.org` o `https://sepolia.basescan.org`.

MetaMask documenta Base y Base Sepolia entre las redes soportadas. Polygon Amoy (chain ID `80002`) queda como alternativa de comparación.

## Por qué no decidir mainnet todavía
La elección de producción requiere medir coste real de transacción, disponibilidad y fiabilidad del RPC, soporte de wallets, experiencia móvil, requisitos de cumplimiento, seguridad del contrato y estrategia de recuperación. La testnet no implica aprobación de token, pagos ni activos con valor monetario.

## Gate de seguridad
La integración on-chain permanece detrás de `WEB3_ENABLED=false` hasta completar:
1. threat model y revisión de contrato;
2. pruebas unitarias, fuzz y análisis estático;
3. revisión externa independiente;
4. política de pausado y respuesta a incidentes;
5. aprobación explícita del propietario del producto.

## Referencias oficiales
- MetaMask — redes compatibles y cómo añadir redes: https://support.metamask.com/configure/networks/how-to-add-a-custom-network-rpc
- MetaMask Developer — redes de test y chain IDs: https://docs.metamask.com/agent-wallet/reference/supported-chains/
- MetaMask Connect EVM: https://docs.metamask.com/metamask-connect/evm/
- Base — información de Base Sepolia: https://docs.base.org/
