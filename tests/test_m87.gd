extends SceneTree
## M87 — Tier 3: Spine-Anchored Realization Layer (StageRealizer). Verifies:
##   - Full 3-tier pipeline (IntentProvider -> SpineCompiler -> StageRealizer)
##     across 6 distinct seeds/biomes produces ok == true stages
##   - Every stage passes StageLoader.validate_stage_data with zero errors
##   - StageLoader.instantiate_stage() builds a valid Node2D that frees cleanly
##   - Exactly 5 dragon coins, valid midpoint/goal_post, spawn-safe enemies,
##     embedded intent_brief carrying all 4 beat summaries

const ProviderScript := preload("res://scripts/gen/intent_provider.gd")
const SpineScript := preload("res://scripts/gen/spine_compiler.gd")
const RealizerScript := preload("res://scripts/gen/stage_realizer.gd")
const LoaderScript := preload("res://scripts/world/stage_loader.gd")

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

func _check(cond: bool, label: String) -> void:
	if not cond:
		_ok = false
		push_error("M87 check failed: " + label)

# Frame-2 runner so autoloads settle before exercising the pipeline.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M87")
			quit(0)
		else:
			push_error("M87 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	var provider: RefCounted = ProviderScript.new()
	var biome_hints: Array[String] = ["", "meadow", "cave", "sky", "castle", "ghost"]

	for seed_i in 6:
		var seed_val := 8700 + seed_i
		var tag := "seed %d / biome '%s'" % [seed_val, biome_hints[seed_i]]

		# --- Full 3-tier pipeline ---
		var brief: Dictionary = provider.generate_brief_deterministic(seed_val, biome_hints[seed_i], 0.5)
		var compiled := SpineScript.compile_spine(brief, seed_val)
		_check(compiled["ok"] as bool, tag + ": spine compiles")
		if not (compiled["ok"] as bool):
			print("  compile errors: ", compiled["errors"])
			continue
		var result := RealizerScript.realize_stage(compiled["spine"], seed_val)
		_check(result["ok"] as bool, tag + ": realize_stage ok")
		if not (result["ok"] as bool):
			print("  realize errors: ", result["errors"])
			continue
		var stage_data: Dictionary = result["stage_data"]

		# --- StageLoader validation gate ---
		var load_errors := LoaderScript.validate_stage_data(stage_data)
		_check(load_errors.is_empty(), tag + ": validate_stage_data clean (%s)" % str(load_errors))

		# --- Clean instantiation & free ---
		var stage: Node2D = LoaderScript.instantiate_stage(stage_data, Vector2.ZERO)
		_check(stage != null and stage is Node2D, tag + ": instantiate_stage returns Node2D")
		if stage != null:
			stage.free()

		# --- Dragon coins: exactly 5 ---
		var dragons: Array = stage_data["dragon_coins"] as Array
		_check(dragons.size() == 5, tag + ": exactly 5 dragon coins (got %d)" % dragons.size())

		# --- Landmarks present & consistent with the spine anchors ---
		_check(stage_data["midpoint"] is Array and (stage_data["midpoint"] as Array).size() == 2, tag + ": midpoint [tx,ty]")
		_check(stage_data["goal_post"] is Array and (stage_data["goal_post"] as Array).size() == 2, tag + ": goal_post [tx,ty]")
		var spine: Dictionary = compiled["spine"]
		var mid: Vector2i = spine["midpoint_tile"]
		var goal: Vector2i = spine["goal_tile"]
		_check((stage_data["midpoint"] as Array)[0] == mid.x and (stage_data["midpoint"] as Array)[1] == mid.y, tag + ": midpoint matches spine")
		_check((stage_data["goal_post"] as Array)[0] == goal.x and (stage_data["goal_post"] as Array)[1] == goal.y, tag + ": goal_post matches spine")

		# --- Safe spawn zone: no enemy within 8 tiles of the spawn tile ---
		var spawn_arr: Array = (stage_data["spawns"] as Dictionary)["default"] as Array
		var enemies: Array = stage_data["enemies"] as Array
		for e_any in enemies:
			var e := e_any as Dictionary
			var dx := int(e["tx"]) - int(spawn_arr[0])
			var dy := int(e["ty"]) - int(spawn_arr[1])
			_check(dx * dx + dy * dy >= 64, tag + ": enemy (%d,%d) outside 8-tile spawn zone" % [int(e["tx"]), int(e["ty"])])

		# --- Embedded intent brief carries the 4-beat design ---
		var ib: Dictionary = stage_data["intent_brief"] as Dictionary
		_check(ib.has("mechanic_to_teach") and str(ib["mechanic_to_teach"]) != "", tag + ": intent_brief.mechanic_to_teach")
		var beats: Array = ib["beat_sheet"] as Array
		_check(beats.size() == 4, tag + ": intent_brief.beat_sheet has 4 strings")
		for b_any in beats:
			_check(b_any is String and not String(b_any).is_empty(), tag + ": beat summary is non-empty String")
		_check(ib.has("signature_set_piece") and ib.has("callback") and ib.has("absurdity_twist"), tag + ": intent_brief design keys")

		# --- Generation meta present ---
		var meta: Dictionary = stage_data["generation_meta"] as Dictionary
		_check(int(meta.get("spine_segments_count", 0)) == (spine["segments"] as Array).size(), tag + ": generation_meta spine count")

	return false