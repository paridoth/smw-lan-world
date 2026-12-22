# SMW LAN World — Architecture & Coding Conventions

## Goal
A Super Mario World–complete (and beyond) 2D platformer in Godot 4.8 designed for 4+ player LAN party free-roam (architectural analogue: *SM64 Coop Deluxe*):
- Every player plays independently on their own screen (no shared screen, no host compositing, no turn waiting).
- Players explore different areas simultaneously or meet in the same area, see each other, and interact in real time.
- **Build Order**: Game + faithful SMW physics + rock-solid netcode + handcrafted levels FIRST; 3-Tier Intentional AI Generation (Intent Brief -> Deterministic Spine -> Realization + Validator) bolts on in Phase 11.

## Quality Bar (Important)
- **Validity is table stakes, not the target.** Levels and mechanics must feel **intentional** and authentically **Super Mario World** (physics constants calibrated to SMW Central documentation).
- **Clean-room assets only**: Never commit ROM-derived binary data or copyrighted rips to this repo.

## Engine & Style Rules
- **Engine**: Godot 4.8 (GDScript 2.0). Never use Godot 3 syntax (use `move_and_slide()`, `super()`, `@export`, `@rpc`, `Vector2i`, `TileMapLayer`, etc.).
- **Viewport & Grid**: `16x16` tile grid, `640x360` virtual resolution, `canvas_items` stretch, `keep` aspect, `Nearest` texture filter.
- **Minimal `.tscn` files**: Keep `scenes/main.tscn` minimal; construct nodes cleanly in GDScript to avoid fragile `.tscn` sub-resource IDs.
- **Zero warnings**: Avoid unused variables/parameters and use clear static typing.

## Collision Layers
- Layer 1 (bit `1`): `World` (solid terrain, slopes, pipes, solid blocks)
- Layer 2 (bit `2`): `OneWay` (one-way semisolid ledges & clouds)
- Layer 3 (bit `4`): `Player` (player CharacterBody2D)
- Layer 4 (bit `8`): `Enemy` (enemies, bosses, active shells)
- Layer 5 (bit `16`): `Interactable` (warps, coins, switches, checkpoints, keyholes)
- Layer 6 (bit `32`): `Hazard` (spikes, lava, munchers, firebars)
- Layer 7 (bit `64`): `Carryable` (shells, P-switches, keys, springboards)
- Layer 8 (bit `128`): `Water` / `Climbable` (water volumes, vines, fences)

## Multi-Area Free-Roam Architecture
- Deterministic 2D spatial grid slots: `world_offset = Vector2((slot_id % 16) * 32768.0, (slot_id / 16) * 32768.0)`.
- `ENetMultiplayerPeer` (UDP `42420`) + UDP LAN discovery (`42421`) + `MultiplayerSpawner` / `MultiplayerSynchronizer`, host-authoritative.
- Each local player's `Camera2D` clamps strictly to their current area's `bounds + world_offset`.
- Warping moves only the warping player to the destination area's `world_offset + spawn_point` and updates their `area_id` in `NetworkManager`.

## GDScript 2.0 Idioms (Avoid These Common Mistakes)
- **Key enums**: Use global `KEY_A`, `KEY_LEFT`, `KEY_SPACE`, `KEY_SHIFT`, `KEY_TAB`, `KEY_ESCAPE` (NEVER `Input.KEY_A`).
- **Dictionary loops**: Use `for key in dict:` and `var val = dict[key]` (NEVER `for k, v in dict:`).
- **Range loops**: Use `for i in range(n):` or `for i in range(1, arr.size()):` (NEVER `0..3` or `arr[1:]`).
- **InputMap**: `InputMap.add_action(name)` then `var ev := InputEventKey.new(); ev.physical_keycode = code; InputMap.action_add_event(name, ev)`.
- **Typed Arrays**: `var ids: Array[String] = []` then append each item (don't return untyped `dict.keys()` directly for `Array[String]`).
- **SceneTree headless tests (`--script`)**: Extend `SceneTree`, implement `func _initialize() -> void:`, load scripts via `load("res://...").new()` (not autoload names), free created nodes, and exit with `quit(0)` or `quit(1)` (NEVER `exit()`).
- **Always verify**: Run `/home/josh/.local/bin/godot --headless --path /home/josh/projects/smw-lan-world --quit-after 2` and the milestone's `--script res://tests/test_mXX.gd` via bash before finishing.
- **Never hang headless tests**: In `SceneTree` tests using `_process()`, set `var _ran: bool = false`, check `if _ran: return true; _ran = true` BEFORE running assertions, and ALWAYS invoke godot with `timeout 20 /home/josh/.local/bin/godot --headless ...` so a runtime error can never spin forever.
