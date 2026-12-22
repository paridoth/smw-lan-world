extends RefCounted
class_name StageValidator
## M88 — Physics Reachability & Intentionality Validator (StageValidator).
## The validator is the product: every generated stage must pass a REAL
## physics-envelope BFS reachability check AND earn its Intentionality &
## Cohesion score before curate_best_stage() may keep it.

const SpineScript := preload("res://scripts/gen/spine_compiler.gd")
const RealizerScript := preload("res://scripts/gen/stage_realizer.gd")
const LoaderScript := preload("res://scripts/world/stage_loader.gd")

# --- Exact SMW tile physics envelope (mirrors SpineCompiler constants) ---
const MAX_RUN_GAP_TILES: int = 7        # max horizontal gap clearable with a full run jump
const MAX_STEP_UP_TILES: int = 3        # max safe single-jump climb
const MAX_SAFE_DROP_TILES: int = 10     # max fall the route guarantees without damage risk
const SPAWN_EXCLUSION_DIST_SQ: int = 64 # (8 tiles)^2 — enemies must not spawn inside

const SCORE_PACING_MAX: float = 25.0
const SCORE_REWARD_MAX: float = 25.0
const SCORE_FAIRNESS_MAX: float = 25.0
const SCORE_COHESION_MAX: float = 25.0


# ------------------------------------------------------------------ helpers

## Builds the platform list (top surfaces) from solids + one_ways.
## Each platform: { "x0": int, "x1": int (exclusive), "y_top": int, "semisolid": bool }.
static func _extract_platforms(stage_data: Dictionary) -> Array[Dictionary]:
	var platforms: Array[Dictionary] = []
	for s in stage_data.get("solids", []):
		var entry: Array = s
		if entry.size() < 4:
			continue
		var tx := int(entry[0])
		var ty := int(entry[1])
		var tw := int(entry[2])
		if tw < 1:
			continue
		platforms.append({ "x0": tx, "x1": tx + tw, "y_top": ty, "semisolid": false })
	for o in stage_data.get("one_ways", []):
		var entry2: Array = o
		if entry2.size() < 3:
			continue
		var tx2 := int(entry2[0])
		var ty2 := int(entry2[1])
		var tw2 := int(entry2[2])
		if tw2 < 1:
			continue
		platforms.append({ "x0": tx2, "x1": tx2 + tw2, "y_top": ty2, "semisolid": true })
	return platforms


## True when a player standing on platform `p` at tile x can traverse to
## platform `q` within the exact SMW jump envelope (bidirectional).
static func _edge_allowed(p: Dictionary, q: Dictionary) -> bool:
	var gap: int = maxi(0, maxi(int(q["x0"]) - int(p["x1"]), int(p["x0"]) - int(q["x1"])))
	if gap > MAX_RUN_GAP_TILES:
		return false
	var rise: int = int(p["y_top"]) - int(q["y_top"])  # positive == climbing upward
	if rise > MAX_STEP_UP_TILES:
		return false
	var fall: int = int(q["y_top"]) - int(p["y_top"])  # positive == dropping downward
	if fall > MAX_SAFE_DROP_TILES:
		return false
	return true


## Returns the index of the platform whose top surface supports tile position
## `pos` (standing position: solid top row == pos.y + 1), or -1.
static func _platform_at(platforms: Array[Dictionary], pos_x: int, pos_y: int) -> int:
	for i in platforms.size():
		var p := platforms[i]
		if pos_x >= int(p["x0"]) and pos_x < int(p["x1"]) and int(p["y_top"]) == pos_y + 1:
			return i
	return -1


## True when landmark tile [lx, ly] stands directly on a visited platform.
static func _platform_visited_for(platforms: Array[Dictionary], visited: Dictionary, lx: int, ly: int) -> bool:
	for idx in visited:
		var p := platforms[idx]
		if lx >= int(p["x0"]) and lx < int(p["x1"]) and int(p["y_top"]) == ly + 1:
			return true
	return false


# ------------------------------------------------------------------ reachability

## REAL physics-envelope BFS over the realized stage's walkable top surfaces.
## Starts on the platform supporting spawns.default and walks the platform-to-
## platform jump graph (gap <= 7 tiles, climb <= 3 tiles, drop <= 10 tiles),
## then checks whether BOTH midpoint and goal_post are reachable.
## Returns { ok, reaches_midpoint, reaches_goal, visited_platforms, total_platforms, errors }.
static func check_reachability(stage_data: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var platforms := _extract_platforms(stage_data)

	if platforms.is_empty():
		errors.append("stage has no walkable platforms (solids/one_ways)")
		return {
			"ok": false, "reaches_midpoint": false, "reaches_goal": false,
			"visited_platforms": 0, "total_platforms": 0, "errors": errors
		}

	var spawns: Dictionary = stage_data.get("spawns", {}) as Dictionary
	var spawn_arr: Array = spawns.get("default", []) as Array
	if spawn_arr.size() < 2:
		errors.append("stage has no spawns.default")
		return {
			"ok": false, "reaches_midpoint": false, "reaches_goal": false,
			"visited_platforms": 0, "total_platforms": platforms.size(), "errors": errors
		}

	var start_idx := _platform_at(platforms, int(spawn_arr[0]), int(spawn_arr[1]))
	if start_idx == -1:
		errors.append("no platform top surface supports spawns.default %s" % str(spawn_arr))
		return {
			"ok": false, "reaches_midpoint": false, "reaches_goal": false,
			"visited_platforms": 0, "total_platforms": platforms.size(), "errors": errors
		}

	# --- BFS over the directed jump graph (edges are bidirectional in SMW). ---
	var visited: Dictionary = { start_idx: true }
	var queue: Array[int] = [start_idx]
	while not queue.is_empty():
		var cur: int = queue.pop_front()
		for i in platforms.size():
			if visited.has(i):
				continue
			if _edge_allowed(platforms[cur], platforms[i]) and _edge_allowed(platforms[i], platforms[cur]):
				visited[i] = true
				queue.append(i)

	var reaches_midpoint := false
	var mid: Array = stage_data.get("midpoint", []) as Array
	if mid.size() >= 2:
		reaches_midpoint = _platform_visited_for(platforms, visited, int(mid[0]), int(mid[1]))
	else:
		errors.append("stage has no midpoint [tx, ty]")

	var reaches_goal := false
	var goal: Array = stage_data.get("goal_post", []) as Array
	if goal.size() >= 2:
		reaches_goal = _platform_visited_for(platforms, visited, int(goal[0]), int(goal[1]))
	else:
		errors.append("stage has no goal_post [tx, ty]")

	if not reaches_midpoint:
		errors.append("midpoint %s is NOT reachable from spawn within the SMW jump envelope" % str(mid))
	if not reaches_goal:
		errors.append("goal_post %s is NOT reachable from spawn within the SMW jump envelope" % str(goal))

	return {
		"ok": reaches_midpoint and reaches_goal,
		"reaches_midpoint": reaches_midpoint,
		"reaches_goal": reaches_goal,
		"visited_platforms": visited.size(),
		"total_platforms": platforms.size(),
		"errors": errors
	}


# ------------------------------------------------------------------ intentionality

## Multi-dimensional Intentionality & Cohesion Scorer (0.0..100.0):
##   pacing_score      — enemy density escalates introduce -> climax        (25)
##   reward_score      — coins & exactly 5 dragon coins spread, not clumped (25)
##   fairness_score    — zero enemies within 8 tiles of spawn               (25)
##   cohesion_score    — brief present, signature props, midpoint before goal(25)
## Returns { pacing_score, reward_score, fairness_score, cohesion_score, total_score, notes }.
static func score_intentionality(stage_data: Dictionary) -> Dictionary:
	var notes: Array[String] = []

	# --- Route span from solids (x extent of the world) ---
	var min_x := 1000000000
	var max_x := -1000000000
	for s in stage_data.get("solids", []):
		var entry: Array = s
		min_x = mini(min_x, int(entry[0]))
		max_x = maxi(max_x, int(entry[0]) + int(entry[2]))
	if max_x <= min_x:
		min_x = 0
		max_x = maxi(int((stage_data.get("size_tiles", [160, 24]) as Array)[0]), 1)

	# --- 1. Pacing & difficulty escalation (enemy density rises per quartile) ---
	var enemies: Array = stage_data.get("enemies", []) as Array
	var beat_counts: Array[int] = [0, 0, 0, 0]
	for e_any in enemies:
		var e := e_any as Dictionary
		var ex := int(e["tx"])
		var frac := float(ex - min_x) / float(maxi(1, max_x - min_x))
		var quartile := clampi(int(frac * 4.0), 0, 3)
		beat_counts[quartile] += 1
	var pacing_score := 0.0
	var total_enemies := int(beat_counts[0]) + int(beat_counts[1]) + int(beat_counts[2]) + int(beat_counts[3])
	if total_enemies == 0:
		pacing_score = SCORE_PACING_MAX * 0.6
		notes.append("pacing: no enemies placed — neutral escalation score")
	else:
		var good_transitions := 0
		for i in 3:
			if int(beat_counts[i]) <= int(beat_counts[i + 1]):
				good_transitions += 1
		pacing_score = SCORE_PACING_MAX * (float(good_transitions) / 3.0)
		if good_transitions < 3:
			notes.append("pacing: enemy density does not escalate introduce -> climax (%s)" % str(beat_counts))

	# --- 2. Reward & coin-arc rhythm (5 dragon coins, spread not clumped) ---
	var dragon_count := (stage_data.get("dragon_coins", []) as Array).size()
	var dragon_component := 10.0
	if dragon_count != 5:
		dragon_component = maxf(0.0, 10.0 - absi(dragon_count - 5) * 3.0)
		notes.append("reward: dragon coins = %d (expected exactly 5)" % dragon_count)

	var collectible_xs: Array[int] = []
	for c in stage_data.get("coins", []):
		collectible_xs.append(int((c as Array)[0]))
	for d in stage_data.get("dragon_coins", []):
		collectible_xs.append(int((d as Array)[0]))
	collectible_xs.sort()
	var reward_spread := 5.0
	if collectible_xs.size() >= 2:
		var span_x := maxi(1, collectible_xs.back() - collectible_xs.front())
		var worst_gap := 0
		for i in range(1, collectible_xs.size()):
			worst_gap = maxi(worst_gap, collectible_xs[i] - collectible_xs[i - 1])
		reward_spread = clampf(15.0 * (1.0 - float(worst_gap) / maxf(1.0, float(span_x) * 0.34)), 0.0, 15.0)
	elif collectible_xs.is_empty():
		notes.append("reward: no coins placed anywhere in the stage")
	var reward_score := clampf(dragon_component + reward_spread, 0.0, SCORE_REWARD_MAX)
	if worst_gap_is_bad(collectible_xs):
		notes.append("reward: coin arc has a clumped/empty stretch — rhythm penalized")

	# --- 3. Safe spawn & anti-unfairness (no enemy within 8 tiles of spawn) ---
	var fairness_score := SCORE_FAIRNESS_MAX
	var spawn_arr: Array = (stage_data.get("spawns", {}) as Dictionary).get("default", []) as Array
	if spawn_arr.size() >= 2:
		for e_any2 in enemies:
			var e2 := e_any2 as Dictionary
			var dx := int(e2["tx"]) - int(spawn_arr[0])
			var dy := int(e2["ty"]) - int(spawn_arr[1])
			if dx * dx + dy * dy < SPAWN_EXCLUSION_DIST_SQ:
				fairness_score -= 9.0
				notes.append("fairness: %s enemy at (%d, %d) sits inside the 8-tile spawn safe zone" % [str(e2["type"]), int(e2["tx"]), int(e2["ty"])])
	else:
		fairness_score = SCORE_FAIRNESS_MAX * 0.5
		notes.append("fairness: no spawns.default to check the safe zone against")
	fairness_score = clampf(fairness_score, 0.0, SCORE_FAIRNESS_MAX)

	# --- 4. Brief-to-stage cohesion (4-beat brief, signature props, ordering) ---
	var cohesion_score := 0.0
	var ib: Dictionary = stage_data.get("intent_brief", {}) as Dictionary
	var beats: Array = ib.get("beat_sheet", []) as Array
	if beats.size() == 4:
		var all_present := true
		for b in beats:
			if typeof(b) != TYPE_STRING or String(b).is_empty():
				all_present = false
		if all_present:
			cohesion_score += 6.0
	notes.append("cohesion: intent_brief beat_sheet %s" % ("complete (4/4)" if beats.size() == 4 else "missing/incomplete"))
	if String(ib.get("mechanic_to_teach", "")) != "":
		cohesion_score += 5.0
	var meta: Dictionary = stage_data.get("generation_meta", {}) as Dictionary
	if not (meta.get("signature_props", []) as Array).is_empty():
		cohesion_score += 8.0
	else:
		notes.append("cohesion: no signature set-piece props embedded")
	var mid_arr: Array = stage_data.get("midpoint", []) as Array
	var goal_arr: Array = stage_data.get("goal_post", []) as Array
	if mid_arr.size() >= 2 and goal_arr.size() >= 2 and int(mid_arr[0]) < int(goal_arr[0]):
		cohesion_score += 6.0
	else:
		notes.append("cohesion: midpoint/goal_post missing or mis-ordered along x")
	cohesion_score = clampf(cohesion_score, 0.0, SCORE_COHESION_MAX)

	var total := clampf(pacing_score + reward_score + fairness_score + cohesion_score, 0.0, 100.0)
	return {
		"pacing_score": snappedf(pacing_score, 0.1),
		"reward_score": snappedf(reward_score, 0.1),
		"fairness_score": snappedf(fairness_score, 0.1),
		"cohesion_score": snappedf(cohesion_score, 0.1),
		"total_score": snappedf(total, 0.1),
		"notes": notes
	}


## True when consecutive collectible x positions leave a suspicious empty stretch.
static func worst_gap_is_bad(xs: Array[int]) -> bool:
	if xs.size() < 2:
		return false
	var span := maxi(1, xs.back() - xs.front())
	var worst := 0
	for i in range(1, xs.size()):
		worst = maxi(worst, xs[i] - xs[i - 1])
	return float(worst) > float(span) * 0.34


# ------------------------------------------------------------------ combined gate

## Combines StageLoader schema validation + BFS reachability + intentionality.
## Returns { ok, score, reachability, intentionality, errors }.
static func validate_and_score(stage_data: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	for err in LoaderScript.validate_stage_data(stage_data):
		errors.append(String(err))

	var reach := check_reachability(stage_data)
	if not (reach["ok"] as bool):
		for err in reach["errors"] as Array[String]:
			errors.append("reachability: " + String(err))

	var intentionality := score_intentionality(stage_data)
	var score := float(intentionality.get("total_score", 0.0))

	return {
		"ok": errors.is_empty() and (reach["ok"] as bool),
		"score": score,
		"reachability": reach,
		"intentionality": intentionality,
		"errors": errors
	}


# ------------------------------------------------------------------ curation loop

## Sample-N-Keep-Best: generates `candidate_count` realizations (seed =
## base_seed + i) through SpineCompiler -> StageRealizer, rejects any failing
## StageLoader validation or BFS reachability, scores every valid candidate,
## and returns the highest-scoring curated stage + full report.
static func curate_best_stage(brief: Dictionary, candidate_count: int = 6, base_seed: int = 100) -> Dictionary:
	var best_stage: Dictionary = {}
	var best_score := -1.0
	var best_seed := -1
	var candidates_evaluated := 0
	var valid_count := 0
	var scores: Array[float] = []

	for i in candidate_count:
		var seed_val := base_seed + i
		candidates_evaluated += 1

		var compiled := SpineScript.compile_spine(brief, seed_val)
		if not (compiled["ok"] as bool):
			continue
		var realized := RealizerScript.realize_stage(compiled["spine"], seed_val)
		if not (realized["ok"] as bool):
			continue

		var stage_data: Dictionary = realized["stage_data"]
		var report := validate_and_score(stage_data)
		if report["ok"] as bool:
			scores.append(float(report["score"]))
			valid_count += 1
			if float(report["score"]) > best_score:
				best_score = float(report["score"])
				best_stage = stage_data
				best_seed = seed_val

	if valid_count == 0:
		return {
			"ok": false, "best_stage": {}, "best_score": 0.0, "best_seed": -1,
			"candidates_evaluated": candidates_evaluated, "valid_count": 0, "scores": scores
		}

	return {
		"ok": true,
		"best_stage": best_stage,
		"best_score": best_score,
		"best_seed": best_seed,
		"candidates_evaluated": candidates_evaluated,
		"valid_count": valid_count,
		"scores": scores
	}