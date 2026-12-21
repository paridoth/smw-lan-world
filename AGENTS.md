# SMW LAN World — Architecture & Coding Conventions

## Goal
A Super Mario World–inspired 2D platformer in Godot 4.8 designed for LAN party free-roam:
- Every player plays independently on their own screen (no shared screen, no turn waiting).
- Players can explore different areas simultaneously or meet in the same area, see each other, and interact (head-bounce, shared blocks, coins, enemies).

## Engine & Style Rules
- **Engine**: Godot 4.8 (GDScript 2.0). Never use Godot 3 syntax (use `move_and_slide()`, `super()`, `@export`, `@rpc`, `Vector2i`, etc.).
- **Viewport**: 640x360 virtual resolution, `canvas_items` stretch mode, `keep` aspect, crisp pixel feel.
- **No external binary assets** in Milestone 1: build visuals procedurally using `_draw()`, `Polygon2D`, `ColorRect`, `Label`, etc.
- **Minimal `.tscn` files**: Keep `scenes/main.tscn` minimal; construct nodes cleanly in GDScript to avoid fragile `.tscn` sub-resource IDs.
- **Avoid unused variable warnings** and keep code clean, modular, and strictly typed where practical.

## Collision Layers
- Layer 1 (bit `1`): `World` (solid ground, walls, pipes, solid blocks)
- Layer 2 (bit `2`): `OneWay` (one-way semisolid platforms)
- Layer 3 (bit `4`): `Player` (player CharacterBody2D)
- Layer 4 (bit `8`): `Enemy` (stompable enemies)
- Layer 5 (bit `16`): `Interactable` (warp portals, coins, triggers)

## Multi-Area Free-Roam Architecture
- Each area has a deterministic `index` and `world_offset = Vector2(index * 32768.0, 0.0)`.
- Area coordinates in `AreaRegistry` are local to the area origin `(0, 0)` and shifted by `world_offset` in world space.
- All peers instantiate the areas at their deterministic `world_offset` so coordinates match identically across host and clients with zero translation drift.
- Each local player's `Camera2D` clamps to their current area's `bounds` shifted by `world_offset`, so players in different areas never see or collide with each other, while players in the same area naturally share physics, blocks, coins, enemies, and player-to-player interactions.
- Warping moves only the warping player to the destination area's `world_offset + spawn_point` and updates their `area_id` in `NetworkManager`.

## Autoloads
1. `AreaRegistry` (`res://autoload/area_registry.gd`)
2. `NetworkManager` (`res://autoload/network_manager.gd`)

## Default Network Ports
- Game ENet port: `42420`
- LAN UDP discovery broadcast port: `42421`
