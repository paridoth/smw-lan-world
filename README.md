# SMW LAN World — v1.0.0

A **Super Mario World–complete (and beyond)** 2D platformer built in **Godot 4.8**, designed for **4–16 player LAN party free-roam** (architectural analogue: *SM64 Coop Deluxe*). Every player gets their own screen — no shared split-screen, no host compositing, no turn waiting. Players explore different areas simultaneously or meet in the same area, see each other, and interact in real time on a persistent shared world. **100% clean-room assets** (no ROM-derived data), faithful SMW physics calibrated to SMW Central documentation, host-authoritative netcode over ENet/UDP.

---

## 🚀 Install (Windows, Linux & Steam Deck)

One-line installers — no build tools required:

**Windows** (PowerShell, from a terminal in the repo folder or after downloading):
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -Command "Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/paridoth/smw-lan-world/master/installers/install-windows.ps1' -OutFile install-windows.ps1; .\install-windows.ps1"
```
(Or grab [`installers/install-windows.bat`](installers/install-windows.bat) and double-click it.)

**Linux** (any distro — installs to `~/.local/share/smw-lan-world`, launcher at `~/.local/bin/smw-lan-world`):
```bash
curl -fsSL https://raw.githubusercontent.com/paridoth/smw-lan-world/master/installers/install-linux.sh | bash
```
Add `-- --server` to also enable the always-on dedicated server (`deploy/smw-lan-server.service`). Use `--uninstall` to remove.

**Steam Deck (SteamOS)** — Desktop Mode terminal, then “Add to Steam”:
```bash
curl -fsSL https://raw.githubusercontent.com/paridoth/smw-lan-world/master/installers/install-steamdeck.sh | bash
```
Installs to `~/Applications/smw-lan-world` (immutable-rootfs friendly: zero sudo, zero pacman) and puts `SMW-LAN-World.desktop` on your Desktop for one right-click → **Add to Steam**.

> Prefer to install from a local clone? Run `./installers/install-linux.sh`, `./installers/install-steamdeck.sh`, or `installers\install-windows.bat` from the repo — they detect the repo copy and skip downloads where possible.

---

## Quick Start: Host / Join on LAN

### Requirements
- **Godot 4.8** runtime (or the exported binaries from `builds/`).
- All machines on the same LAN segment (multicast/broadcast-friendly network).

### Host a game
1. Launch the game: `godot --path /path/to/smw-lan-world` (or run the exported binary).
2. In the lobby, pick your player color and click **Host**.
3. The host runs an **ENet multiplayer server** on port **42420** by default (editable in the lobby UI).
4. Clients see the game appear automatically in the LAN server browser.

### Join a game
- **UDP auto-discovery (default, zero-config):** Hosts broadcast announcements every second on UDP port **42421**. Client lobbies show discovered servers live (name, address, player count) — just click one and connect. No IP typing needed.
- **Join by IP:** If discovery is blocked by router/firewall, enter the host's IP manually in the lobby and connect to the gameplay port (**42420** by default).

### Dedicated headless server
```bash
godot --path /home/josh/projects/smw-lan-world -- --server
```
The `--server` flag starts a host-authoritative dedicated server (no rendering, no local player). Players connect to it like any hosted lobby.

**Firewall note:** open UDP `42420` (gameplay) and UDP `42421` (LAN discovery) if a firewall is active.

---

## Always-On Dedicated Server (systemd)

A ready-made user unit ships at [`deploy/smw-lan-server.service`](deploy/smw-lan-server.service):

```bash
# Install the unit for your user:
mkdir -p ~/.config/systemd/user
cp deploy/smw-lan-server.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now smw-lan-server.service

# Watch logs:
journalctl --user -u smw-lan-server.service -f
```

The unit runs `godot --headless --path <project> -- --server` with automatic restart. For external dashboards, watch `user://server_status.json` written by the admin CLI.

### Admin CLI commands
The dedicated server embeds a structured admin command processor (`scripts/server/dedicated_admin_cli.gd`):

| Command | Effect |
|---|---|
| `help` | List available commands |
| `status` | Capture a live JSON status snapshot (uptime, peers, rules) |
| `players` | List connected players with their current area |
| `kick <peer>` | Kick a peer (with reason) |
| `rules <key> <value>` | Live-tweak party/server rules (friendly fire, auto-bubble, difficulty…) |
| `save` | Request world-state save |
| `event <type> <area>` | Trigger a live world event in a target area |

---

## Controls

Full **gamepad support** plus clean **keyboard defaults**, all remappable at runtime.

### Keyboard (defaults)
| Action | Keys |
|---|---|
| Move | `A/D` or arrow keys (`W/S` for vines/pipes) |
| Jump | `Space`, `Z`, or `K` |
| Spin / Cape jump | `E`, `X`, or `L` |
| Run / Grab / Throw | `Shift` or `J` |
| Fire Flower / Cape dive | `F` or `G` |
| Reserve item box | `Tab` or `Q` |
| Pause / Party menu | `Esc` |

### Gamepad (defaults, SNES/Xbox layout)
| Action | Buttons |
|---|---|
| Move | D-Pad / Left stick |
| Jump | `A` (alt: `B`) |
| Spin / Cape jump | `Y` or `LB` |
| Run / Grab | `RB` / `LB` / triggers |
| Cape / Fire | `X` / Right trigger |
| Reserve box | `Back/Select` |
| Pause | `Start` |

### Remapping
Bindings are remappable live at runtime (keyboard keys + joypad buttons) and persist to **`user://controls.json`** (`~/.local/share/godot/app_userdata/...`). Delete that file to reset to defaults. Analog sticks apply a 0.25 deadzone.

---

## Full Content Overview

### 65 Handcrafted Stages across 9 Worlds
- **Worlds 1–7** — Yoshi's Meadow, Donut Highlands, Vanilla Caverns, Twin Bridges & Skyways, Forest of Illusion, Chocolate Crags, Valley of Bowser (incl. fortress Reznor fights and the Final Boss Clown Car showdown).
- **Star Road** — 5 secret stages with **bidirectional shortcuts** woven into the main campaign.
- **Special World + Autumn Overworld reward** — 8 expert stages unlocked via Star Road; completing them transforms the Autumn Overworld as a victory reward.
- **233 Dragon Coins**, **4 Switch Palaces** (color-switch puzzle palaces that live-unlock exits), and **7 Boss Archetypes** with co-op HP scaling.

### Co-op Synergies & LAN Party Modes
- **3-Player Totem Stack** — stack teammates to reach high ledges.
- **Partner Throw Boost** — hurl a partner for extra distance (shells, P-switches, springboards).
- **Dual-Stomp Shockwave** — simultaneous stomps unleash a shockwave that clears nearby enemies.
- **Party Modes:** Coin Rush, Speedrun Relay, Super Crown Keep-Away (free-roam tag), Co-op Boss Rush Arena.
- **Live Spectator Camera** — spectate a friend's run in real time; **Party Awards** screen closes out each session.

### 3-Tier Intentional AI World Generator — the "Endless Star Road" AI Frontier
Procedurally generated content that *feels intentional*, built in three tiers:
1. **Intent Brief** — pluggable `IntentProvider` emits a structured creative brief for the area.
2. **Deterministic Spine** — `SpineCompiler` compiles the brief into a guaranteed-passable, seeded layout spine.
3. **Realization + Validation** — `StageRealizer` decorates and realizes the spine, then a **Physics Reachability & Intentionality Validator** audits every generated stage (and curation loops on failure).

The **Endless Star Road** frontier streams these AI-generated areas live via the spatial grid — an infinite cooperative bonus world bolted onto the fixed campaign. Plus: a **Collaborative LAN Level Editor**, custom content packs, and a mod loader under **`user://mods/`**.

### Persistent Shared World
Host-authoritative session with JSON world-state save/load (switch-palace unlocks, bridges/boulders, goal posts) so progress survives sessions.

---

## Running Automated Tests

The unified regression suite runs the headless boot check plus every milestone test (**95+ tests**, `tests/test_m01.gd` … `test_m96.gd`, auto-discovered):

```bash
./scripts/run_tests.sh            # full suite (95 tests + boot check)
./scripts/run_tests.sh m90 m93    # filtered subset only
```

Each test is wrapped in `timeout` so a headless run can never hang; the suite prints a per-test PASS/FAIL line and a final summary. Set `GODOT_BIN` if your Godot binary lives elsewhere than `/home/josh/.local/bin/godot`.

## Cross-Platform Exports (Linux & Windows)

Export presets for **Linux x86_64**, **Windows Desktop**, and a **Linux Dedicated Server** live in `export_presets.cfg`:

```bash
scripts/export_builds.sh --all           # Linux + Windows + server builds -> builds/
scripts/export_builds.sh --linux         # Linux binary only
scripts/export_builds.sh --windows       # Windows .exe only
scripts/export_builds.sh --server        # Dedicated server binary only
scripts/export_builds.sh --dry-run       # Validate presets & print commands (no export)
```

Outputs land in `builds/linux/`, `builds/windows/`, and `builds/server/` (ignored by git). Requires Godot 4.8 export templates installed for the matching presets.

---

## Architecture Notes
- **Engine:** Godot 4.8, GDScript 2.0 — see [`AGENTS.md`](AGENTS.md) and [`DESIGN.md`](DESIGN.md) for collision layers, networking, and conventions.
- **Networking:** `ENetMultiplayerPeer` (UDP gameplay) + UDP LAN discovery broadcasts, host-authoritative `MultiplayerSpawner`/`MultiplayerSynchronizer`, delta-compressed snapshots, 16-player stress-tested.
- **Free-roam world:** deterministic 2D spatial grid slots with 32768-unit offsets; each camera clamps strictly to its area's bounds.

**v1.0.0** — Release ready. Enjoy the LAN party! 🍄