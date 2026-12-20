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
