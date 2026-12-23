#!/usr/bin/env bash
# =============================================================================
# M94 — Unified Automated Regression Suite (smw-lan-world)
#
# Runs the Godot 4.8 headless boot check plus every milestone test
# (tests/test_m01.gd .. test_m93.gd), or an optional filtered subset.
#
# Usage:
#   ./scripts/run_tests.sh            # full suite (all 93 tests + boot check)
#   ./scripts/run_tests.sh m90 m93    # only test_m90..test_m93 (inclusive)
#
# Note on 2-process ENet tests (e.g. test_m10 / test_m26): these tests spawn
# their own dedicated server child process internally via OS.create_process(),
# so a plain single Godot invocation per test already covers both processes.
# Each invocation is wrapped in `timeout` and must exit 0.
# =============================================================================
set -u

# Repo root is resolved relative to this script (works locally AND in CI),
# overridable via SMW_PROJECT_DIR.
PROJECT_DIR="${SMW_PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

# --- Resolve Godot binary: env GODOT_BIN -> known install -> PATH ------------
resolve_godot() {
	if [[ -n "${GODOT_BIN:-}" && -x "$GODOT_BIN" ]]; then
		echo "$GODOT_BIN"
		return 0
	fi
	if [[ -x "/home/josh/.local/bin/godot" ]]; then
		echo "/home/josh/.local/bin/godot"
		return 0
	fi
	if command -v godot >/dev/null 2>&1; then
		command -v godot
		return 0
	fi
	return 1
}

GODOT="$(resolve_godot || true)"
if [[ -z "${GODOT:-}" ]]; then
	echo "ERROR: could not resolve Godot binary (set GODOT_BIN, install to" >&2
	echo "       /home/josh/.local/bin/godot, or put 'godot' on PATH)." >&2
	exit 1
fi

# --- Normalize optional filter args (mNN / NN forms -> lowercase mNN) --------
FILTERS=()
for arg in "$@"; do
	norm="$(printf '%s' "$arg" | tr '[:upper:]' '[:lower:]')"
	[[ "$norm" =~ ^m?[0-9]+$ ]] || { echo "ERROR: bad filter '$arg' (expected e.g. m90 or 90)" >&2; exit 2; }
	norm="m${norm#m}"
	FILTERS+=("$norm")
done

keep_test() {
	# $1 = milestone id like "m42"
	local id="$1" f
	if [[ ${#FILTERS[@]} -eq 0 ]]; then
		return 0
	fi
	for f in "${FILTERS[@]}"; do
		[[ "$id" == "$f" ]] && return 0
	done
	return 1
}

TOTAL=0
FAILED=0
FAILED_NAMES=()
START_EPOCH="$(date +%s)"

echo "==================================================================="
echo " smw-lan-world regression suite (M94)"
echo " Godot:   $GODOT"
echo " Project: $PROJECT_DIR"
if [[ ${#FILTERS[@]} -gt 0 ]]; then
	echo " Filters: ${FILTERS[*]}"
fi
echo "==================================================================="

# --- Boot check --------------------------------------------------------------
run_boot_check() {
	if ! timeout 25 "$GODOT" --headless --path "$PROJECT_DIR" --quit-after 2 \
		> /tmp/smw_m94_boot.log 2>&1; then
		local rc=$?
		echo "BOOT CHECK: FAIL (exit $rc) — see /tmp/smw_m94_boot.log"
		TOTAL=$((TOTAL + 1))
		FAILED=$((FAILED + 1))
		FAILED_NAMES+=("boot-check")
		return 1
	fi
	echo "BOOT CHECK: PASS"
	return 0
}

if run_boot_check; then
	TOTAL=$((TOTAL + 1))
fi

# --- Milestone tests ---------------------------------------------------------
while IFS= read -r test_path; do
	name="$(basename "$test_path" .gd)"      # e.g. test_m42
	id="${name#test_}"                        # e.g. m42
	keep_test "$id" || continue

	if timeout 30 "$GODOT" --headless --path "$PROJECT_DIR" \
		--script "res://tests/${name}.gd" > "/tmp/smw_m94_${id}.log" 2>&1; then
		echo "PASS  $name"
	else
		rc=$?
		echo "FAIL  $name (exit $rc, log: /tmp/smw_m94_${id}.log)"
		FAILED=$((FAILED + 1))
		FAILED_NAMES+=("$name")
	fi
	TOTAL=$((TOTAL + 1))
done < <(find "$PROJECT_DIR/tests" -maxdepth 1 -name 'test_m*.gd' | sort)

ELAPSED=$(( $(date +%s) - START_EPOCH ))

# --- Summary -----------------------------------------------------------------
if [[ $FAILED -gt 0 ]]; then
	echo "-------------------------------------------------------------------"
	echo "Failed tests: ${FAILED_NAMES[*]}"
fi
echo "SUITE RESULT: $((TOTAL - FAILED))/$TOTAL PASSED in ${ELAPSED}s"
[[ $FAILED -eq 0 ]] && exit 0 || exit 1