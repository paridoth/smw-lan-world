# SMW LAN World — Master Design Document & 96-Milestone Build Plan (v3)

## 1. Vision, Precedent & Core Pillars

**SMW LAN World** is an open-ended, **Super Mario World–complete (and beyond)** 2D platformer built in **Godot 4.8** for **4+ player LAN party free-roam** (architectural analogue: ***SM64 Coop Deluxe***):

1. **Zero-Friction Independent Free-Roam**: Players roam a persistent shared world simultaneously on separate screens—no camera tether, no split-screen compositing on host, no turn waiting.
2. **Seamless Shared Presence**: Players in different areas play independently; players in the same area immediately see each other and interact in real time.
3. **Faithful SMW Physics & Vocabulary**: Movement constants are implemented faithfully from **SMW Central** documentation (`snesrev/smw` and `mstan/SuperMarioWorldRecomp` as behavioral references). *"Familiar"* does real work here.
4. **Configurable Party Rules**: Host toggles player collision, head-bouncing, grab/throw, shared vs. per-player pickups, friendly shell hits, and warp-to-friend live.
5. **Shared World Progression, Personal Loadout**: Switch Palaces, secret exits, Overworld paths, and Dragon Coins unlock live for everyone and persist in the host save; power-ups, Reserve Item Box, Yoshi mounts, and coins are personal, with fast respawns and no Game Over.
6. **Intentional AI-Generated Areas (After Game Is Fun)**: Build order is strictly **game + faithful physics + netcode + hand-authored levels FIRST**, then bolt on the **3-Tier Intentional AI Generation Subsystem**.

**Quality Bar**: Validity is table stakes, not the target. Levels (handcrafted and AI-generated) must feel **intentional**. AI absurdity is a **feature**, expressed strictly on the Intent Layer so weird briefs stay playable by construction.

## 2. System Architecture

- **Engine**: Godot 4.8, GDScript 2.0, `TileMapLayer` + `TileSet` terrain rules, `640x360` virtual viewport (`16x16` tile grid, `Nearest` filter).
- **Networking**: `ENetMultiplayerPeer` (UDP `42420`) + UDP LAN discovery (`42421`) + `MultiplayerSpawner` / `MultiplayerSynchronizer`, host-authoritative, per-client `Camera2D` (host never composites).
- **Spatial Grid & Streaming**: Deterministic 2D grid slots (`world_offset = Vector2((slot_id % 16) * 32768.0, (slot_id / 16) * 32768.0)`). Phase 1 loads 4 generic areas; Phase 7+ streams active areas/chunks on demand with interest filtering.
- **Clean-Room Assets**: Zero ROM-derived binary data in repo; procedural/original bundled assets + optional `user://mods/` local pack loader.
- **Collision Layers**: `1`: World, `2`: OneWay, `3`: Player, `4`: Enemy, `5`: Interactable, `6`: Hazard, `7`: Carryable, `8`: Water/Climbable.
- **Party Rules**: `player_head_bounce` (`true`), `player_solid_collision` (`false`), `player_grab_throw` (`true`), `shared_pickups` (`false`), `friendly_shell_hits` (`false`), `allow_warp_to_friend` (`true`), `coop_assist_respawn` (`true`), `pvp_tag_mode` (`false`).

## 3. Intentional AI Level Generation Subsystem (3-Tier Architecture)

Core lesson from prior art (`janEbert/SMWLevelGenerator`): **The validator is the product; the generator is trivial.**

1. **Tier 1 — Intent Layer (`IntentProvider`)**: Pluggable LLM (local `qwen4-35b-a3b` or hosted API) authors a JSON **Level Design Brief**: 4-beat teaching arc, difficulty curve, one signature set-piece, planned callbacks, optional secret exit clue, and optional **absurdity hook** (absurdity lives ONLY here).
2. **Tier 2 — Structure Layer (`SpineCompiler`)**: 100% deterministic. Compiles the brief into a **guaranteed-walkable topological spine** using exact owned SMW physics reachability envelopes, placing beat anchors, gating, checkpoints, set-piece arena, and secret fork.
3. **Tier 3 — Realization Layer (`StageRealizer`)**: Grammar/WFC/small-model fills tiles, enemies, blocks, coins, and secrets strictly around the locked spine. Never invents the route.
4. **Validator & Curation Loop (`StageValidator`)**:
   - **Hard Gate**: Computes exact physics reachability (start -> midpoint -> goal + secret exit, zero softlocks); rejects & resamples failures at the realization tier.
   - **Soft Gate**: Scores intentionality (pacing arc, beat fidelity, callback payoff, sightlines, density). Samples `N` candidates and keeps the best (curated peak quality is the metric).

### Open Design Decisions (Resolved in Their Target Phases)
1. Intent-layer brief JSON schema (`M85`)
2. Chunk streaming & authoritative interest-management granularity (`M51`)
3. Realization-tier reachability & intentionality validator heuristics (`M88`)
4. Optional corpus provenance & size (if grammar-mining/fine-tuning is ever added)
5. Hosted vs. local LLM default for `IntentProvider` (`M85`)

## 4. Complete 12-Phase, 96-Milestone Build Plan (`M01`–`M96`)

### Phase 1: Core Engine, Networking & Generic Free-Roam Prototype (`M01`–`M10`)
- **M01**: Project Skeleton & Area Registry (`project.godot`, `scenes/main.tscn`, `autoload/area_registry.gd`)
- **M02**: ENet Network Manager & Party Rules (`autoload/network_manager.gd`)
- **M03**: UDP LAN Auto-Discovery (`42421`) & Dedicated `--server` Flag
- **M04**: Procedural 16x16 Generic Area Builder (`scripts/world/area_builder.gd`)
- **M05**: Bidirectional Warp Portals — Pipes & Doors (`scripts/world/warp_portal.gd`)
- **M06**: Faithful SMW Core Player Physics & Area-Clamped Camera (`scripts/player/player.gd`)
- **M07**: Smooth Multiplayer Player Sync & Configurable Interactions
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
- **M28**: Blue & Silver P-Switches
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
- **M43**: Castle & Fortress Hazards (Thwomp, Thwimp, Dry Bones, Bony Beetle, Firebar, Podoboo, Ball 'n' Chain)
- **M44**: Bullet Bills, Banzai Bills & Enraged Wiggler

### Phase 6: Boss Encounters & Co-op Scaling (`M45`–`M50`)
- **M45**: Boss Arena Controller, Late-Join Entry & Co-op HP Scaling
- **M46**: Reznor (Fortress Rotating Wheel Boss)
- **M47**: Koopaling Archetypes A (Tilting Lava Platform & Wall-Climb Stun)
- **M48**: Koopaling Archetypes B (Decoy Pipe Pop & Fire/Shell Spin)
- **M49**: Big Boo Boss (Ghost House Grab-Block Battle)
- **M50**: Final Boss: Multi-Phase Clown Car Showdown & LAN Credits

### Phase 7: Playable Overworld Map & Area/Chunk Streaming (`M51`–`M58`)
- **M51**: On-Demand `AreaManager` & Chunk Streaming + Interest Filtering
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

### Phase 9: 16-bit Clean-Room SNES Art, Parallax & Retro Audio (`M69`–`M76`)
- **M69**: 16x16 Clean-Room Tilesets & `TileSet` Auto-Tiling (7 Biomes + Animated Water/Lava)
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

### Phase 11: Intentional 3-Tier AI World Generation & Live Level Editor (`M85`–`M91`)
- **M85**: Tier 1 — Intent Layer Brief Schema & Pluggable `IntentProvider` (Local/Hosted LLM)
- **M86**: Tier 2 — Deterministic Spine Compiler (`SpineCompiler`) with Exact SMW Physics Envelopes
- **M87**: Tier 3 — Spine-Anchored Realization Layer (`StageRealizer`, Grammar/WFC/Small Model)
- **M88**: Physics Reachability & Intentionality Validator + Curation Loop (`StageValidator`)
- **M89**: Live AI Frontier ("Endless Star Road" Streaming Generated Areas to LAN Clients)
- **M90**: Collaborative LAN Level Editor, Custom Pack Browser & `user://mods/` Loader
- **M91**: Always-On Dedicated Server Admin CLI & Status Dashboard

### Phase 12: Hardening, Performance & Release Packaging (`M92`–`M96`)
- **M92**: 16-Player Headless Bot Stress Test & Delta-Compression Tuning
- **M93**: Desync & Edge-Case Hardening Suite
- **M94**: Unified Automated Regression Suite (`scripts/run_tests.sh`)
- **M95**: Cross-Platform Export Presets (Linux & Windows)
- **M96**: LAN Party Quick-Start `README.md` & `v1.0.0` Release Tag
