# SMW LAN World — Master Design Document & 96-Milestone Build Plan

## 1. Vision & Design Pillars

**SMW LAN World** is an open-ended, **Super Mario World–complete (and beyond)** 2D platformer built in **Godot 4.8** from the ground up for **LAN party free-roam**:

1. **Zero-Friction Independent Free-Roam**: Up to 16 players on LAN roam completely independently across any stage, sub-area, or the Overworld Map—no shared camera, no tethering, no waiting for turns.
2. **Seamless Shared Presence**: The instant two or more players enter the same area, they see each other and interact in real time—bouncing off heads, tossing friends or shells, triggering switches, fighting bosses, and discovering secret exits together.
3. **Configurable Party Rules**: The host controls the exact flavor of multiplayer chaos (solid player collision, head-bouncing, grab/throw teammates, shared vs. personal pickups, friendly shell hits, warp-to-friend).
4. **Shared World Progression, Personal Loadout**: Switch Palaces, secret exits, Overworld paths, and Dragon Coin/Star totals unlock live for the whole party and persist in the host's world save; power-ups, Reserve Item Box, Yoshi mounts, and coins are personal, with fast respawns and zero Game Over interruptions.
5. **Full 16-bit SMW Feature Parity — Then Beyond**: Reaches the mechanical density of *Super Mario World* (96-exit-style secrets, Cape flight, 4 Yoshi colors, slopes, swimming, climbing fences, Ghost Houses, Castles, Bosses, Switch Palaces, Star Road, Special World), and then pushes further with **Co-op Party Modes**, **Live LAN Level Editor**, **Procedural Endless Star Road**, and **Dedicated Server** support.

## 2. System Architecture

### 2.1 Multi-Area Spatial Island & Streaming Architecture
- **Deterministic Spatial Grid**: Every area has an integer `slot_id` and deterministic world offset:
  `world_offset = Vector2((slot_id % 16) * 32768.0, (slot_id / 16) * 32768.0)`
  Supports **256 areas** with `< 0.03 px` float32 precision and **zero coordinate translation bugs** between peers.
- **Active Area Streaming (`AreaManager`)**:
  - **Phase 1**: Loads the 4 lightweight generic test areas at startup.
  - **Phase 3+**: Server keeps an area instantiated only while `player_count >= 1` (plus a 30s grace period before unloading); clients instantiate only the single area their local player currently occupies.
- **Interest Filtering**: Position/entity RPCs include `area_id` (or are routed only to peers in the same `area_id`).
- **Authority Matrix**:
  - **Player movement & camera**: Owner-authoritative with smooth remote interpolation (`~30–60 Hz` state snapshots).
  - **World state, warps, blocks, switches, enemies, bosses, pickups, party rules, world save**: Server-authoritative.

### 2.2 Technical Standards
- **Engine**: Godot 4.8, GDScript 2.0 (strict typing, clean signals, zero Godot 3 APIs).
- **Resolution & Grid**: `16x16 px` tile grid, `640x360` virtual viewport (`canvas_items`, `keep` aspect, `Nearest` texture filter).
- **Standardized Collision Layers**:
  - `1` (`1`): `World` — solid terrain, slopes, pipes, solid blocks
  - `2` (`2`): `OneWay` — semisolid ledges & cloud platforms
  - `3` (`4`): `Player` — player bodies
  - `4` (`8`): `Enemy` — enemies, bosses, active shells
  - `5` (`16`): `Interactable` — warps, coins, switches, checkpoints, keyholes
  - `6` (`32`): `Hazard` — spikes, lava, munchers, firebars
  - `7` (`64`): `Carryable` — shells, P-switches, keys, springboards, POW blocks
  - `8` (`128`): `Water` / `Climbable` — water volumes, vines, fences

### 2.3 Configurable Party Rules (`PartyRules`)
- `player_head_bounce` (default `true`)
- `player_solid_collision` (default `false`)
- `player_grab_throw` (default `true`)
- `shared_pickups` (default `false`)
- `friendly_shell_hits` (default `false`)
- `allow_warp_to_friend` (default `true`)
- `coop_assist_respawn` (default `true`)
- `pvp_tag_mode` (default `false`)

## 3. Complete 12-Phase, 96-Milestone Master Build Plan (`M01`–`M96`)

### Phase 1: Core Engine, Networking & Generic Free-Roam Prototype (`M01`–`M10`)
- **M01**: Project Skeleton & Area Registry (`project.godot`, `scenes/main.tscn`, `autoload/area_registry.gd`)
- **M02**: ENet Network Manager & Party Rules (`autoload/network_manager.gd`)
- **M03**: UDP LAN Auto-Discovery (port `42421`) & Dedicated `--server` Flag
- **M04**: Procedural 16x16 Generic Area Builder (`scripts/world/area_builder.gd`)
- **M05**: Bidirectional Warp Portals — Pipes & Doors (`scripts/world/warp_portal.gd`)
- **M06**: SMW Core Player Movement & Area-Clamped Camera (`scripts/player/player.gd`)
- **M07**: Smooth Multiplayer Player Sync & Configurable Interactions (head-bounce, push, grab/throw)
- **M08**: Synced Interactive World Objects (`question_block.gd`, `coin_pickup.gd`, `brick_block.gd`)
- **M09**: Stompable Test Enemy (`test_enemy.gd`) & Fast Respawn
- **M10**: Lobby UI, Live HUD, `main.gd` & 2-Instance Local LAN Smoke Test

### Phase 2: Full SMW Movement, Physics & Terrain Mastery (`M11`–`M18`)
- **M11**: Slopes (45°/26.5°) & Crouch-Sliding
- **M12**: One-Way Clouds, Moving Platforms & Falling Donut Bridges
- **M13**: Water Volumes & SMW Swimming Physics
- **M14**: Climbable Vines, Wire Fences & Flip Panels
- **M15**: Unified Carry, Drop, Kick & Upward-Throw System
- **M16**: Portable Springboards & Triangular Wall-Run Blocks
- **M17**: Conveyor Belts, Ice Physics & Wind Zones
- **M18**: Co-op Bubble Respawn & Partner Assist

### Phase 3: Power-Ups, Reserve Box & Yoshi Mounts (`M19`–`M26`)
- **M19**: Power-Up State Machine (`Small`, `Super`, `Fire`, `Cape`) & Hitbox Scaling
- **M20**: Reserve Item Box & Drop Mechanic
- **M21**: Super Mushroom, Fire Flower & Starman
- **M22**: Cape Feather (Spin Attack, Takeoff, Glide & Dive-Bomb)
- **M23**: Yoshi Mount Core (Ride, Tongue, Swallow & Flutter)
- **M24**: 4 Yoshi Shell Powers & Color Variants (Green/Red/Blue/Yellow)
- **M25**: Baby Yoshi, Berries & Yoshi Wings Coin Heaven
- **M26**: Power-Up & Mount Network Sync Audit

### Phase 4: Interactive Blocks, Switches, Secrets & Persistence (`M27`–`M34`)
- **M27**: Rotating Turn Blocks, Multi-Coin, Invisible & Vine Blocks
- **M28**: Blue & Silver P-Switches (Timed Coin/Block & Enemy Swap)
- **M29**: ON/OFF Switches & Dotted Track/Block Toggles
- **M30**: Color Switch Palaces (Yellow/Green/Red/Blue Live Global Unlock)
- **M31**: Midpoint Tape Gates, Goal Posts & Bonus Star Roulette
- **M32**: Key & Keyhole Secret Exits
- **M33**: Dragon Coins (5-Per-Stage) & Exit Progress Trackers
- **M34**: `WorldState` JSON Save / Load & Backup System

### Phase 5: Classic SMW Enemy Bestiary (`M35`–`M44`)
- **M35**: `EnemyBase` Architecture, Activation Radius & Combo Score Matrix
- **M36**: Galoombas, Paragoombas & Rex
- **M37**: Koopas (4 Colors), Beach Koopas & Paratroopas
- **M38**: Piranha Plants, Jumping Piranhas, Venus Fire & Munchers
- **M39**: Spiny, Buzzy Beetle, Lakitu (Stealable Cloud) & Swooper
- **M40**: Chargin' Chuck Variants & Monty Mole
- **M41**: Underwater Enemies (Cheep-Cheep, Blooper, Urchin, Rip Van Fish, Torpedo Ted)
- **M42**: Ghost House Enemies (Multi-Player Gaze Boo, Big Boo, Eerie, Boo Rings)
- **M43**: Castle Hazards (Thwomp, Thwimp, Dry Bones, Bony Beetle, Firebar, Podoboo, Ball 'n' Chain)
- **M44**: Bullet Bills, Banzai Bills & Enraged Wiggler

### Phase 6: Boss Encounters & Co-op Scaling (`M45`–`M50`)
- **M45**: Boss Arena Controller, Late-Join Entry & Co-op HP Scaling
- **M46**: Reznor (Fortress Rotating Wheel Boss)
- **M47**: Koopaling Archetypes A (Tilting Lava Platform & Wall-Climb Stun)
- **M48**: Koopaling Archetypes B (Decoy Pipe Pop & Fire/Shell Spin)
- **M49**: Big Boo Boss (Ghost House Grab-Block Battle)
- **M50**: Final Boss: Multi-Phase Clown Car Showdown & LAN Credits

### Phase 7: Playable Overworld Map & Area Streaming (`M51`–`M58`)
- **M51**: On-Demand `AreaManager` Streaming (Dynamic Server/Client Area Lifecycle)
- **M52**: Interactive Overworld Map Engine (Nodes, Paths, Locked Routes)
- **M53**: Live Friend Pins & Map Telemetry + Warp-to-Friend
- **M54**: Animated Path, Bridge & Boulder Unlocks
- **M55**: Sub-Maps & Star Road / Special World Transitions
- **M56**: Data-Driven `TileMapLayer` Stage Loader (`StageData` JSON/Scene)
- **M57**: Camera Zones, Auto-Scroll & Bonus Sub-Areas
- **M58**: Non-Blocking Pause Menu, World Checklist & Host Rules Editor

### Phase 8: Full Handcrafted Campaign Worlds (`M59`–`M68`)
- **M59**: World 1 — Yoshi's Meadow (4 Stages + Yellow Switch Palace + Castle 1)
- **M60**: World 2 — Donut Highlands (5 Stages + Ghost House 1 + Green Switch Palace + Castle 2)
- **M61**: World 3 — Vanilla Caverns (5 Stages + Fortress + Red Switch Palace + Castle 3)
- **M62**: World 4 — Twin Bridges & Skyways (5 Stages + Sky Fortress + Castle 4)
- **M63**: World 5 — Forest of Illusion (5 Stages + Ghost House 2 + Blue Switch Palace + Castle 5)
- **M64**: World 6 — Chocolate Crags (5 Dynamic Stages + Fortress + Castle 6)
- **M65**: World 7 — Valley of Bowser (5 Stages + Ghost House 3 + Fortress + Final Castle)
- **M66**: Star Road (5 Secret Stages + 5 Bidirectional World Shortcuts)
- **M67**: Special World (8 Expert Stages + Autumn Overworld Reward)
- **M68**: Automated Campaign Exit & Graph-Reachability Audit

### Phase 9: 16-bit SNES Art, Parallax & Retro Audio (`M69`–`M76`)
- **M69**: 16x16 SNES Tilesets & Auto-Tiling (7 Biomes + Animated Water/Lava)
- **M70**: Multi-Layer Parallax Backgrounds per Biome
- **M71**: Animated 16-bit Player `SpriteFrames` & 16-Color Shader Palette Swap
- **M72**: Animated Enemy, Block, Particle & Iris-Out Transitions
- **M73**: Retro SFX Synthesizer & Area-Filtered `AudioManager`
- **M74**: Adaptive Area Music & Starman/P-Switch/Hurry Themes
- **M75**: Full Gamepad Support & Remappable Controls
- **M76**: Integer Pixel Scaling & Optional CRT Scanline Filter

### Phase 10: Beyond SMW — Co-op Synergies & LAN Party Modes (`M77`–`M84`)
- **M77**: Co-op Synergies (3-Player Totem Stack, Mid-Air Throw Boost, Dual-Stomp Shockwave)
- **M78**: Radial Quick-Emotes, Map Pings & Compact LAN Chat
- **M79**: Live World Events (Golden Coin Rush & Star Meteor)
- **M80**: Party Mode: Timed Coin Rush & Speedrun Relay
- **M81**: Party Mode: Free-Roam Tag / Super Crown Keep-Away
- **M82**: Co-op Boss Rush Arena
- **M83**: Live Friend Spectator Camera
- **M84**: End-of-Session LAN Party Awards Screen

### Phase 11: Beyond SMW — Live Level Editor & Endless Star Road (`M85`–`M91`)
- **M85**: In-Game 16x16 Tile & Entity Level Editor + Instant Playtest
- **M86**: Collaborative LAN Co-Editing (Live Multi-Cursor Sync)
- **M87**: Custom Stage & World Pack Browser + Auto Host-to-Client Transfer
- **M88**: Procedural Seeded Stage Generator (Guaranteed-Solvable Chunks)
- **M89**: Endless Star Road Co-op Gauntlet with Modifiers
- **M90**: Custom PNG Tileset & Sprite Mod Loader (`user://mods/`)
- **M91**: Always-On Dedicated Server Admin CLI & Status Dashboard

### Phase 12: Hardening, Performance & Release Packaging (`M92`–`M96`)
- **M92**: 16-Player Headless Bot Stress Test & Delta-Compression Tuning
- **M93**: Desync & Edge-Case Hardening Suite
- **M94**: Unified Automated Regression Suite (`scripts/run_tests.sh`)
- **M95**: Cross-Platform Export Presets (Linux & Windows)
- **M96**: LAN Party Quick-Start `README.md` & `v1.0.0` Release Tag
