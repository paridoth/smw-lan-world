#!/usr/bin/env bash
# =============================================================================
# SMW LAN World — Linux installer
#
# Usage:
#   ./installers/install-linux.sh [--dir <path>] [--server] [--uninstall] [--dry-run]
#   curl -fsSL https://raw.githubusercontent.com/paridoth/smw-lan-world/master/installers/install-linux.sh | bash
#
# Options:
#   --dir <path>    Install directory (default: ~/.local/share/smw-lan-world)
#   --server        Also install & enable deploy/smw-lan-server.service (user unit)
#   --uninstall     Remove launcher, desktop entry, service and install dir
#   --dry-run       Print every action without touching the filesystem or network
#
# Behavior:
#   1. If run from inside the repo (project.godot two levels up), the local
#      copy is used as the install source.
#   2. Otherwise tries to download the latest GitHub Release asset
#      (smw-lan-world-linux-x86_64.zip).
#   3. Fallback: git clone the repo + download the official Godot 4.8-stable
#      Linux x86_64 runtime into <install-dir>/godot, and launch via
#      `godot --path <install-dir>/game`.
#
# Creates:
#   ~/.local/bin/smw-lan-world                    (launcher)
#   ~/.local/share/applications/smw-lan-world.desktop
# =============================================================================
set -euo pipefail

REPO_SLUG="paridoth/smw-lan-world"
REPO_BRANCH="master"
GODOT_VERSION="4.8-stable"
GODOT_LINUX_URL="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip"

INSTALL_DIR="${SMW_LAN_INSTALL_DIR:-$HOME/.local/share/smw-lan-world}"
BIN_DIR="$HOME/.local/bin"
DESKTOP_DIR="$HOME/.local/share/applications"
LAUNCHER="$BIN_DIR/smw-lan-world"
DESKTOP_FILE="$DESKTOP_DIR/smw-lan-world.desktop"
SERVICE_NAME="smw-lan-server.service"
INSTALL_SERVER=0
DO_UNINSTALL=0
DRY_RUN=0

# --- Arg parsing -------------------------------------------------------------
while [[ $# -gt 0 ]]; do
	case "$1" in
		--dir)        INSTALL_DIR="$2"; shift ;;
		--server)     INSTALL_SERVER=1 ;;
		--uninstall)  DO_UNINSTALL=1 ;;
		--dry-run)    DRY_RUN=1 ;;
		-h|--help)    sed -n '2,25p' "$0"; exit 0 ;;
		*) echo "Unknown option: $1 (try --help)" >&2; exit 2 ;;
	esac
	shift
done

# --- Helpers -----------------------------------------------------------------
log() { printf '%s\n' "$*"; }

# run <description> <cmd...> — executes only when not in dry-run mode.
run() {
	local desc="$1"; shift
	if [[ $DRY_RUN -eq 1 ]]; then
		log "[dry-run] $desc"
	else
		"$@"
	fi
}

# Script location -> repo root (if we were invoked from inside a clone).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
IN_REPO=0
[[ -f "$REPO_ROOT/project.godot" ]] && IN_REPO=1

# =============================================================================
# Uninstall path
# =============================================================================
if [[ $DO_UNINSTALL -eq 1 ]]; then
	log "Uninstalling SMW LAN World…"
	run "disable + stop $SERVICE_NAME (if present)" bash -c \
		"systemctl --user disable --now '$SERVICE_NAME' >/dev/null 2>&1 || true"
	run "remove unit file"            rm -f "$HOME/.config/systemd/user/$SERVICE_NAME"
	run "reload user systemd"         bash -c "systemctl --user daemon-reload || true"
	run "remove launcher $LAUNCHER"   rm -f "$LAUNCHER"
	run "remove desktop entry"        rm -f "$DESKTOP_FILE"
	run "update desktop db"           bash -c "command -v update-desktop-database >/dev/null && update-desktop-database '$DESKTOP_DIR' || true"
	run "remove install dir $INSTALL_DIR" rm -rf "$INSTALL_DIR"
	log "Uninstall complete."
	exit 0
fi

# =============================================================================
# Install path
# =============================================================================
log "Installing SMW LAN World to: $INSTALL_DIR"

if [[ $DRY_RUN -eq 1 ]]; then
	log "[dry-run] mkdir -p '$INSTALL_DIR' '$BIN_DIR' '$DESKTOP_DIR'"
	log "[dry-run] fetch source (in-repo copy=$IN_REPO; else GitHub latest release, fallback clone)"
else
	mkdir -p "$INSTALL_DIR" "$BIN_DIR" "$DESKTOP_DIR"
fi

# --- 1. Try to fetch the latest Linux release zip asset ----------------------
GOT_RELEASE=0
try_release() {
	local tmp_zip
	tmp_zip="$(mktemp --suffix=.zip 2>/dev/null || echo /tmp/smw-lan-release.zip)"
	log "Looking for latest release asset on github.com/$REPO_SLUG …"
	if [[ $DRY_RUN -eq 1 ]]; then
		log "[dry-run] curl GitHub API -> find 'smw-lan-world-linux-x86_64.zip' -> unzip into '$INSTALL_DIR'"
		return 1   # dry-run always falls through to show the fallback path
	fi
	local api_json asset_url
	api_json="$(curl -fsSL "https://api.github.com/repos/$REPO_SLUG/releases/latest" 2>/dev/null)" || return 1
	asset_url="$(printf '%s' "$api_json" \
		| grep -o '"browser_download_url": *"[^"]*smw-lan-world-linux-x86_64\.zip"' \
		| head -n1 | sed 's/.*"\(https[^"]*\)"/\1/')" || true
	[[ -n "${asset_url:-}" ]] || return 1
	log "Downloading release asset: $asset_url"
	curl -fsSL "$asset_url" -o "$tmp_zip" || { rm -f "$tmp_zip"; return 1; }
	unzip -o -q "$tmp_zip" -d "$INSTALL_DIR"
	rm -f "$tmp_zip"
	GOT_RELEASE=1
}

GOT_FALLBACK=0
setup_fallback() {
	if [[ $IN_REPO -eq 1 ]]; then
		log "Using local repo copy at: $REPO_ROOT"
	else
		log "Cloning https://github.com/$REPO_SLUG ($REPO_BRANCH) into '$INSTALL_DIR/game' …"
		run "clone repo" git clone --depth 1 --branch "$REPO_BRANCH" \
			"https://github.com/$REPO_SLUG.git" "$INSTALL_DIR/game"
	fi
	log "Fetching Godot ${GODOT_VERSION} Linux x86_64 runtime into '$INSTALL_DIR/godot' …"
	if [[ $DRY_RUN -eq 1 ]]; then
		log "[dry-run] download $GODOT_LINUX_URL -> unzip --wildcards 'Godot_v*_linux.x86_64' into '$INSTALL_DIR/godot'"
	else
		mkdir -p "$INSTALL_DIR/godot"
		local tmp_zip
		tmp_zip="$(mktemp --suffix=.zip)"
		curl -fsSL "$GODOT_LINUX_URL" -o "$tmp_zip"
		unzip -o -q "$tmp_zip" 'Godot_v*_linux.x86_64' -d "$INSTALL_DIR/godot"
		chmod +x "$INSTALL_DIR/godot/"Godot_v* || true
		rm -f "$tmp_zip"
	fi
	GOT_FALLBACK=1
}

if try_release; then
	log "Installed from GitHub release."
else
	setup_fallback
	if [[ $DRY_RUN -eq 1 && $IN_REPO -eq 0 ]]; then
		log "[dry-run] would have cloned repo (no release asset found)."
	fi
fi

# --- 2. Launcher --------------------------------------------------------------
LAUNCHER_BODY='#!/usr/bin/env bash
# SMW LAN World launcher (generated by install-linux.sh)
set -euo pipefail
DIR="$HOME/.local/share/smw-lan-world"
# Allow custom install dir override:
[[ -n "${SMW_LAN_DIR:-}" ]] && DIR="$SMW_LAN_DIR"
if [[ -x "$DIR/smw-lan-world.x86_64" ]]; then
	exec "$DIR/smw-lan-world.x86_64" "$@"
fi
exec "$DIR/godot/"Godot_v*_linux.x86_64 --path "$DIR/game" "$@"
'

log "Creating launcher: $LAUNCHER"
if [[ $DRY_RUN -eq 1 ]]; then
	log "[dry-run] write + chmod +x '$LAUNCHER'"
else
	printf '%s\n' "$LAUNCHER_BODY" > "$LAUNCHER"
	chmod +x "$LAUNCHER"
fi

# --- 3. Desktop entry ----------------------------------------------------------
DESKTOP_BODY="[Desktop Entry]
Type=Application
Name=SMW LAN World
Comment=Co-op Super Mario World-style LAN party platformer (Godot 4.8)
Exec=$LAUNCHER %U
Icon=applications-games
Terminal=false
Categories=Game;Platformer;
Keywords=mario;platformer;coop;lan;godot;
StartupNotify=true
"

log "Creating desktop entry: $DESKTOP_FILE"
if [[ $DRY_RUN -eq 1 ]]; then
	log "[dry-run] write '$DESKTOP_FILE'"
else
	printf '%s\n' "$DESKTOP_BODY" > "$DESKTOP_FILE"
	command -v update-desktop-database >/dev/null && \
		update-desktop-database "$DESKTOP_DIR" 2>/dev/null || true
fi

# --- 4. Optional dedicated-server unit ------------------------------------------
if [[ $INSTALL_SERVER -eq 1 ]]; then
	log "Installing dedicated server unit: $SERVICE_NAME"
	if [[ $DRY_RUN -eq 1 ]]; then
		log "[dry-run] render deploy/smw-lan-server.service with paths -> ~/.config/systemd/user/"
		log "[dry-run] systemctl --user daemon-reload && enable --now $SERVICE_NAME"
	else
		mkdir -p "$HOME/.config/systemd/user"
		local_unit="$REPO_ROOT/deploy/$SERVICE_NAME"
		if [[ ! -f "$local_unit" ]]; then
			# Not in repo — fetch just the unit file from GitHub raw.
			curl -fsSL "https://raw.githubusercontent.com/$REPO_SLUG/$REPO_BRANCH/deploy/$SERVICE_NAME" \
				-o "$HOME/.config/systemd/user/$SERVICE_NAME"
		else
			sed -e "s#/home/josh/projects/smw-lan-world#$INSTALL_DIR/game#" \
				-e "s#/home/josh/.local/bin/godot#$INSTALL_DIR/godot/Godot_v${GODOT_VERSION}_linux.x86_64#" \
				"$local_unit" > "$HOME/.config/systemd/user/$SERVICE_NAME"
		fi
		systemctl --user daemon-reload
		systemctl --user enable --now "$SERVICE_NAME"
	fi
fi

# --- Done -----------------------------------------------------------------------
if [[ $DRY_RUN -eq 1 ]]; then
	log "[dry-run] done — no files were written."
else
	if command -v "$LAUNCHER" >/dev/null 2>&1 || [[ -x "$BIN_DIR" ]]; then :; fi
	log ""
	log "Installed! Launch with:  smw-lan-world"
	[[ ":$PATH:" == *":$BIN_DIR:"* ]] || log "NOTE: $BIN_DIR is not on PATH — add it or run $LAUNCHER directly."
fi