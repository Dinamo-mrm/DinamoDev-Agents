# Wallet and chain decision — Module 1

## Decision status
**Proposed for approval, not activated:** Base Sepolia for testnet prototyping; Base mainnet only after security, legal/compliance and operational gates pass.

## Why Base is the leading candidate
- The approved wallet is MetaMask and Base is supported as an EVM network.
- Base Sepolia has chain ID 84532; Base Mainnet has chain ID 8453.
- The same EVM wallet address and Solidity/EVM tooling can be used across Base and Polygon, reducing integration complexity.
- A single EVM adapter keeps the first wallet implementation smaller than maintaining both EVM and Solana program stacks.

## Alternatives
- Polygon PoS: valid EVM alternative; Amoy testnet chain ID 80002. Re-evaluate if game transaction cost, ecosystem partners or agent identity/reputation standards make it more compelling.
- Solana: MetaMask now supports Solana through a separate Connect integration, but it requires a different program/tooling model than Solidity/EVM. Keep out of the first adapter unless a product requirement justifies it.

## Implementation sequence
1. Keep all game credits, ore, XP and inventory off-chain in the game ledger.
2. Add wallet-link proof using a one-time server nonce and signature. Wallet linking is optional.
3. Prototype read-only wallet status on Base Sepolia.
4. Add a testnet-only asset contract only after threat modelling and test coverage.
5. Perform independent contract audit, operational runbook and legal/compliance review.
6. Ask the player to confirm every transaction. No autonomous signing or transfers.

## References
- MetaMask supported networks: https://support.metamask.com/configure/networks/how-to-add-a-custom-network-rpc
- MetaMask Connect EVM: https://docs.metamask.com/metamask-connect/evm/
- Base chain ID reference (Base Sepolia 84532 / Mainnet 8453): https://docs.base.org/base-chain/api-reference/ethereum-json-rpc-api/eth_chainId
- Polygon Amoy reference: https://support.polygon.technology/support/solutions/articles/82000907114-how-to-add-the-polygon-amoy-testnet-to-your-wallet

## Important
This is a technical recommendation, not a decision to deploy or issue a token. No mainnet contracts, token sales, staking, yield or custody are part of Module 1.
