# Module 1 Economy Model

## Two separated ledgers

### Game ledger
The first release uses demo credits and resources with no redemption or cash value. Every state change is server-authoritative in production. During the Godot scaffold, values are local and disposable.

### External asset ledger
A later Web3 adapter may record approved digital asset transfers. It is not the source of truth for demo credits, XP, or ore. No bridge between game credits and crypto is enabled in Module 1.

## Resource loop

Mine → refine → list → match → settle → distribute net proceeds.

## Trade settlement invariant

For each completed trade:
- buyer's spend equals seller proceeds + marketplace fee (plus any explicitly configured reserve);
- inventory leaves seller exactly once and arrives to buyer exactly once;
- the trade has one terminal status;
- retrying the same idempotency key returns the original result;
- failed settlement changes neither balances nor inventory.

## Passive activity

A player can earn in-game proceeds while away only from previously listed goods or active contracts that are actually matched and completed. No guaranteed yield, staking, interest, token emission, or pay-for-idle mechanic is part of this module.

## Wallet

MetaMask connection is optional and authentication-only at first. The game must remain fully playable without a wallet. Real asset transfer requires a separately approved chain, contract review, legal/compliance review, explicit transaction confirmation and security audit.
