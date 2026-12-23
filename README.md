# Orange Survival — clean rebuild

This branch is the clean implementation track. The original branches are left unchanged.

## Confirmed requirements

- Competitive shooter for a game jam.
- LAN multiplayer is in scope; prioritize a simple working implementation.
- Four weapon inventory slots, selected with number keys 1–4.
- Inventory logic is separate from the player controller.
- Each player starts with 250 money.
- Each player starts with 0 orange juice and a default capacity of 100.
- Weapon models can be added later.

## Current foundation

- `scripts/weapons/weapon_data.gd`: reusable weapon configuration resource.
- `scripts/inventory/inventory.gd`: four-slot inventory and active-slot selection.
- `game_manager.gd`: player resources keyed by multiplayer peer ID.

## Architecture target

- `player/`: player scene, movement, input, health, and player composition.
- `scripts/inventory/`: inventory state only; no movement or UI code.
- `scripts/weapons/`: weapon data and weapon behavior.
- `scripts/multiplayer/`: host/join, player spawning, and replicated game state.
- `ui/`: menus, HUD, inventory display, and leaderboard.
- `worlds/`: match maps and spawn points.

## Implementation order

1. Player scene and movement.
2. Inventory input and HUD.
3. Weapon firing and damage.
4. Match flow and player respawning.
5. LAN host/join and replicated state.
6. Money/orange-juice gameplay use and polish.

Gameplay rules not yet confirmed are intentionally not hard-coded into the foundation.
