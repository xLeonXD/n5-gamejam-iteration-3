# Orange Survival

A Godot 4.8 multiplayer game project.

## Current structure

- `project.godot` — project settings, input actions, and autoloads.
- `main.tscn`, `main.gd` — main menu and LAN host/join flow.
- `game_manager.gd` — per-player money and orange-juice state.
- `scenes/player.tscn` — the active player scene.
- `scripts/player/player_controller.gd` — player movement, camera input, and transform synchronization.
- `scripts/multiplayer/network_manager.gd` — ENet host/client setup.
- `worlds/arena.tscn`, `worlds/arena.gd` — active arena and multiplayer player spawning.
- `scripts/inventory/inventory.gd` — separate four-slot inventory logic.
- `scripts/weapons/weapon_data.gd` — reusable weapon configuration resource.
- `ui/Leaderboard.tscn`, `ui/leaderboard.gd` — leaderboard layout and script; retained for future integration.

## Confirmed foundation

- LAN play between separate game instances has been tested by the project owner.
- Inventory has four slots, intended for selection with number keys 1–4.
- Each player starts with 250 money.
- Each player starts with 0 orange juice, with a default capacity of 100.
- Weapon models and unfinished gameplay rules are intentionally not implemented yet.

## Project hygiene

The active player implementation is `scenes/player.tscn` with `scripts/player/player_controller.gd`.
The older root-level player scene/controller and the unused sandbox scene/assets were removed from this cleanup branch to eliminate duplicate implementations. The unused `game_manager.tscn` wrapper was also removed; `game_manager.gd` remains the autoload.

Godot-generated `.uid` and import metadata files are retained where they belong to active project resources. Do not remove them casually.

## Important multiplayer note

The current transform synchronization is a basic prototype, not authoritative competitive netcode. Keep gameplay validation and important state changes server-authoritative as the multiplayer systems grow.
