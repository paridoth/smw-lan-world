extends SceneTree
## M88 — Physics Reachability & Intentionality Validator (StageValidator). Verifies:
##   - curate_best_stage(brief, 6, 42) evaluates 6 candidates, returns ok with
##     valid_count >= 1, best_score >= 60.0, best_score == max(scores), and the
##     kept stage passes BOTH StageLoader.validate_stage_data() and
##     check_reachability()
##   - check_reachability() REJECTS a goal_post stranded across an impossible
##     20-tile chasm
##   - score_intentionality() penalizes an enemy sitting directly on spawn

const ValidatorScript := preload("res://scripts/gen/stage_validator.gd")
const ProviderScript := preload("res://scripts/gen/intent_provider.gd")
const LoaderScript := preload("res://scripts/world/stage_loader.gd")

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

func _check(cond: bool, label: String) -> void:
	if not cond:
		_ok = false
		push_error("M88 check failed: " + label)

# Frame-2 runner so autoloads settle before exercising the validator.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M88")
			quit(0)
		else:
			push_error("M88 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	# --- 1. Sample-N-Keep-Best curation loop over a deterministic brief ---
	var provider := ProviderScript.new()
	var brief: Dictionary = provider.generate_brief_deterministic(99, "", 0.5)
	var curated := ValidatorScript.curate_best_stage(brief, 6, 42)

	_check(curated["candidates_evaluated"] == 6, "curate evaluated exactly 6 candidates (got %d)" % int(curated["candidates_evaluated"]))
	_check(curated["valid_count"] >= 1, "at least one valid curated stage (valid_count=%d)" % int(curated["valid_count"]))
	_check(curated["ok"] == true, "curate_best_stage ok == true")

	var best_score := float(curated["best_score"])
	_check(best_score >= 60.0, "best_score >= 60.0 (got %.1f)" % best_score)

	var scores: Array = curated["scores"] as Array
	var max_score := -1.0
	for s in scores:
		max_score = maxf(max_score, float(s))
	_check(absf(best_score - max_score) < 0.001, "best_score (%.2f) == max(scores) (%.2f)" % [best_score, max_score])

	var best_stage: Dictionary = curated["best_stage"] as Dictionary
	_check(not best_stage.is_empty(), "best_stage is a non-empty StageData")
	var load_errors := LoaderScript.validate_stage_data(best_stage)
	_check(load_errors.is_empty(), "best_stage passes StageLoader.validate_stage_data (%s)" % str(load_errors))
	var reach := ValidatorScript.check_reachability(best_stage)
	_check(reach["ok"] == true, "best_stage passes check_reachability")
	if not (reach["ok"] == true):
		print("  reachability errors: ", reach["errors"])

	# --- 2. BFS reachability REJECTS an impossible 20-tile chasm before goal ---
	# Left platform spans tiles [0..20), right platform [41..61) -> a 21-tile gap,
	# far beyond MAX_RUN_GAP_TILES (7). Midpoint is fine; goal is unreachable.
	var tampered := {
		"id": "tampered_chasm",
		"display_name": "Tampered Chasm Stage",
		"biome": "meadow",
		"size_tiles": [80, 24],
		"spawns": { "default": [5, 12] },
		"solids": [[0, 13, 20, 11], [41, 13, 20, 11]],
		"one_ways": [],
		"blocks": [],
		"coins": [[10, 11], [50, 11]],
		"dragon_coins": [[15, 12], [18, 12], [44, 12], [47, 12], [55, 12]],
		"enemies": [],
		"midpoint": [10, 12],
		"goal_post": [50, 12]
	}
	_check(LoaderScript.validate_stage_data(tampered).is_empty(), "tampered stage is schema-valid")
	var tamper_reach := ValidatorScript.check_reachability(tampered)
	_check(tamper_reach["ok"] == false, "check_reachability rejects the 20-tile chasm")
	_check(tamper_reach["reaches_midpoint"] == true, "midpoint IS reachable in tampered stage")
	_check(tamper_reach["reaches_goal"] == false, "goal_post is NOT reachable across the chasm")

	# --- 3. Intentionality scorer penalizes an enemy directly on top of spawn ---
	var unfair := {
		"id": "unfair_spawn",
		"display_name": "Unfair Spawn Stage",
		"biome": "meadow",
		"size_tiles": [60, 24],
		"spawns": { "default": [5, 12] },
		"solids": [[0, 13, 60, 11]],
		"one_ways": [],
		"blocks": [],
		"coins": [[20, 12], [40, 12]],
		"dragon_coins": [[8, 12], [16, 12], [24, 12], [32, 12], [48, 12]],
		"enemies": [{"type": "galoomba", "tx": 5, "ty": 12, "variant": ""}],
		"midpoint": [20, 12],
		"goal_post": [50, 12],
		"intent_brief": {
			"mechanic_to_teach": "springboard",
			"beat_sheet": ["a", "b", "c", "d"],
			"signature_set_piece": "", "callback": "", "absurdity_twist": ""
		}
	}
	var unfair_score := ValidatorScript.score_intentionality(unfair)
	_check(float(unfair_score["fairness_score"]) < 25.0, "enemy on spawn is penalized (fairness=%.1f)" % float(unfair_score["fairness_score"]))
	_check(float(unfair_score["fairness_score"]) <= 16.0, "enemy on spawn heavily penalized (fairness=%.1f)" % float(unfair_score["fairness_score"]))

	var clean := unfair.duplicate(true)
	clean["enemies"] = [{"type": "galoomba", "tx": 40, "ty": 12, "variant": ""}]
	var clean_score := ValidatorScript.score_intentionality(clean)
	_check(float(clean_score["fairness_score"]) == 25.0, "spawn-safe enemy costs nothing (fairness=%.1f)" % float(clean_score["fairness_score"]))

	return false