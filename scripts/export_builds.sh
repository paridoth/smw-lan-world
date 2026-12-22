#!/usr/bin/env bash
# M95 — Cross-platform export helper for SMW LAN World.
#
# Usage:
#   scripts/export_builds.sh --all [--dry-run]
#   scripts/export_builds.sh --linux [--dry-run]
#   scripts/export_builds.sh --windows [--dry-run]
#   scripts/export_builds.sh --server [--dry-run]
#
# --dry-run validates that res://export_presets.cfg exists and prints the
# exact `godot --headless --export-release` commands without running them
# (useful when export templates are not yet downloaded).

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PRESETS_CFG="${PROJECT_DIR}/export_presets.cfg"
GODOT_BIN="${GODOT_BIN:-/home/josh/.local/bin/godot}"

DO_LINUX=0
DO_WINDOWS=0
DO_SERVER=0
DRY_RUN=0

usage() {
	echo "Usage: $(basename "$0") [--linux|--windows|--server|--all] [--dry-run]" >&2
	exit 1
}

while [[ $# -gt 0 ]]; do
	case "$1" in
		--linux) DO_LINUX=1 ;;
		--windows) DO_WINDOWS=1 ;;
		--server) DO_SERVER=1 ;;
		--all) DO_LINUX=1; DO_WINDOWS=1; DO_SERVER=1 ;;
		--dry-run) DRY_RUN=1 ;;
		*) usage ;;
	esac
	shift
done

if [[ ${DO_LINUX} -eq 0 && ${DO_WINDOWS} -eq 0 && ${DO_SERVER} -eq 0 ]]; then
	# Bare --dry-run implies validating/printing every target.
	if [[ ${DRY_RUN} -eq 1 ]]; then
		DO_LINUX=1; DO_WINDOWS=1; DO_SERVER=1
	else
		usage
	fi
fi

if [[ ! -f "${PRESETS_CFG}" ]]; then
	echo "ERROR: ${PRESETS_CFG} not found." >&2
	exit 1
fi

# Validate the presets file is a readable ConfigFile-style INI with all three presets.
for preset in 0 1 2; do
	if ! grep -q "^\[preset\.${preset}\]$" "${PRESETS_CFG}"; then
		echo "ERROR: [preset.${preset}] missing from export_presets.cfg." >&2
		exit 1
	fi
done

mkdir -p "${PROJECT_DIR}/builds/linux" "${PROJECT_DIR}/builds/windows" "${PROJECT_DIR}/builds/server"

run_export() {
	local preset_name="$1" out_path="$2"
	local cmd=("${GODOT_BIN}" --headless --path "${PROJECT_DIR}" --export-release "${preset_name}" "${out_path}")
	if [[ ${DRY_RUN} -eq 1 ]]; then
		echo "[dry-run] ${cmd[*]}"
	else
		echo "Exporting '${preset_name}' -> ${out_path}"
		"${cmd[@]}"
	fi
}

[[ ${DO_LINUX} -eq 1 ]] && run_export "Linux x86_64" "${PROJECT_DIR}/builds/linux/smw-lan-world.x86_64"
[[ ${DO_WINDOWS} -eq 1 ]] && run_export "Windows Desktop" "${PROJECT_DIR}/builds/windows/smw-lan-world.exe"
[[ ${DO_SERVER} -eq 1 ]] && run_export "Linux Dedicated Server" "${PROJECT_DIR}/builds/server/smw-lan-server.x86_64"

if [[ ${DRY_RUN} -eq 1 ]]; then
	echo "Dry run OK: presets validated, output dirs ready."
else
	echo "Done. Builds in ${PROJECT_DIR}/builds/"
fi