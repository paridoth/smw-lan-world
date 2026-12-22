extends SceneTree
## M86 — Tier 2: Deterministic Spine Compiler. Verifies:
##   - 12 IntentBriefs across seeds/biomes/absurdity levels all compile with ok == true
##     and pass SpineCompiler.verify_spine_reachability() with zero errors
##   - Reproducibility: same brief + same seed yields identical segments
##   - All 4 beat roles present; landmark anchors strictly ordered left-to-right
##   - verify_spine_reachability rejects deliberately broken spines (gap=12, step-up=8)

const SchemaScript := preload("res://scripts/gen/intent_brief_schema.gd")
const ProviderScript := preload("res://scripts/gen/intent_provider.gd")
const SpineScript := preload("res://scripts/gen/spine_compiler.gd")

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

func _check(cond: bool, label: String) -> void:
	if not cond:
		_ok = false
		push_error("M86 check failed: " + label)

# Frame-2 runner so autoloads settle before exercising the compiler.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M86")
			quit(0)
		else:
			push_error("M86 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	var provider: RefCounted = ProviderScript.new()

	# --- 12 briefs across seeds, biomes, and absurdity levels all compile & verify ---
	var biome_hints: Array[String] = ["", "meadow", "cave", "sky", "", "castle", "ghost", "water", "", "star", "special", "forest"]
	for seed_i in 12:
		var seed_val := 5000 + seed_i
		var absurdity := 0.0 if seed_i == 3 else (0.9 if seed_i == 8 else 0.5)
		var brief: Dictionary = provider.generate_brief_deterministic(seed_val, biome_hints[seed_i], absurdity)
		var result := SpineScript.compile_spine(brief, seed_val)
		_check(result["ok"] as bool, "seed %d compiles" % seed_val)
		if not (result["ok"] as bool):
			print("  errors: ", result["errors"])
			continue
		var spine: Dictionary = result["spine"]
		var verify := SpineScript.verify_spine_reachability(spine)
		_check(verify["ok"] as bool, "seed %d spine reachability" % seed_val)
		if not (verify["ok"] as bool):
			print("  verify errors: ", verify["errors"])
		_check(int(verify["max_gap_tiles"]) <= SpineScript.MAX_RUN_GAP_TILES, "seed %d max gap within envelope" % seed_val)
		_check(int(verify["max_step_up_tiles"]) <= SpineScript.MAX_STEP_UP_TILES, "seed %d max step-up within envelope" % seed_val)

		# Every beat role represented in segments; beats reported.
		var segs: Array = spine["segments"] as Array
		var roles := {}
		for seg_any in segs:
			var seg := seg_any as Dictionary
			roles[String(seg["beat_role"])] = true
		for role in SchemaScript.BEAT_ROLES:
			_check(roles.has(role), "seed %d segments include role '%s'" % [seed_val, role])
		var beats_reported: Array = spine["beats"] as Array
		_check(beats_reported.size() == 4, "seed %d reports 4 beats" % seed_val)

		# Landmark anchors strictly ordered left-to-right.
		var xs: Array[int] = [
			int((spine["spawn_tile"] as Vector2i).x),
			int((spine["midpoint_tile"] as Vector2i).x),
			int((spine["set_piece_tile"] as Vector2i).x),
			int((spine["callback_tile"] as Vector2i).x),
			int((spine["goal_tile"] as Vector2i).x)
		]
		var ordered := true
		for i in range(1, xs.size()):
			if xs[i] <= xs[i - 1]:
				ordered = false
		_check(ordered, "seed %d landmarks strictly left-to-right" % seed_val)

	# --- Reproducibility: same brief + same seed -> identical segments ---
	var rep_brief: Dictionary = provider.generate_brief_deterministic(777, "castle", 0.5)
	var spine_a: Dictionary = SpineScript.compile_spine(rep_brief, 777)["spine"]
	var spine_b: Dictionary = SpineScript.compile_spine(rep_brief, 777)["spine"]
	_check(spine_a["segments"] == spine_b["segments"], "same brief+seed produces identical segments")

	# --- Broken spines are rejected by verify_spine_reachability ---
	# (a) gap of 12 tiles between consecutive platforms.
	var broken_gap: Dictionary = spine_a.duplicate(true)
	var bsegs: Array = broken_gap["segments"] as Array
	var mid := bsegs.size() / 2
	var target := bsegs[mid] as Dictionary
	target["x_tile"] = int(target["x_tile"]) + 12 - int(target["gap_before_tiles"])
	target["gap_before_tiles"] = 12
	_check(not (SpineScript.verify_spine_reachability(broken_gap)["ok"] as bool), "rejects gap=12 tiles")

	# (b) step-up of 8 tiles into a raised platform.
	var broken_step: Dictionary = spine_a.duplicate(true)
	var bsegs2: Array = broken_step["segments"] as Array
	var target2 := bsegs2[mid] as Dictionary
	target2["y_tile"] = clampi(int(target2["y_tile"]) - 8, SpineScript.GROUND_Y_MIN_TILE, SpineScript.GROUND_Y_MAX_TILE)
	if int((bsegs2[mid - 1] as Dictionary)["y_tile"]) - int(target2["y_tile"]) < 8:
		# ensure the step actually became >= 8 by lowering the previous platform too
		(bsegs2[mid - 1] as Dictionary)["y_tile"] = int(target2["y_tile"]) + 8
	var step_verify := SpineScript.verify_spine_reachability(broken_step)
	var actual_step: int = 0
	for i in range(1, bsegs2.size()):
		actual_step = maxi(actual_step, int((bsegs2[i - 1] as Dictionary)["y_tile"]) - int((bsegs2[i] as Dictionary)["y_tile"]))
	_check(actual_step >= 8 and not (step_verify["ok"] as bool), "rejects step-up=%d tiles" % actual_step)

	# --- Invalid brief is rejected by compile_spine (Tier 1 gate) ---
	var bad_brief: Dictionary = rep_brief.duplicate(true)
	bad_brief["biome"] = "volcano"
	var bad_result := SpineScript.compile_spine(bad_brief, 777)
	_check(not (bad_result["ok"] as bool), "invalid brief fails compilation")

	return false