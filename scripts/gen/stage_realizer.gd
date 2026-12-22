extends RefCounted
class_name StageRealizer
## M87 — Tier 3: Spine-Anchored Realization Layer.
## Takes a validated Tier 2 spine (from SpineCompiler) and populates a
## complete, playable StageData Dictionary around it WITHOUT ever inventing
## or breaking the route: every spine segment becomes solid ground geometry
## verbatim, then signature props, biome-appropriate enemies, coin arcs over
## gaps, power-up question blocks, exactly 5 dragon coins, midpoint gate and
## goal post are placed around the guaranteed landmarks.

const SpineScript := preload("res://scripts/gen/spine_compiler.gd")
const LoaderScript := preload("res://scripts/world/stage_loader.gd")

## Tier 1 brief biome -> StageLoader biome mapping (StageLoader uses
## "cavern"/"plains" where the IntentBrief uses "cave"/"forest").
const BIOME_MAP: Dictionary = {
	"meadow": "meadow", "cave": "cavern", "sky": "sky", "forest": "plains",
	"castle": "castle", "ghost": "ghost", "water": "water", "star": "star",
	"special": "special"
}

## Biome-appropriate enemy pools — ONLY types present in StageLoader.ENEMY_SCRIPTS.
const BIOME_ENEMIES: Dictionary = {
	"meadow": ["galoomba", "koopa"],
	"plains": ["galoomba", "koopa"],
	"cavern": ["galoomba", "koopa", "spiny"],
	"sky": ["swooper", "koopa"],
	"water": ["water", "piranha_plant"],
	"ghost": ["ghost", "swooper"],
	"castle": ["castle", "chargin_chuck", "bullet_bill"],
	"star": ["galoomba", "koopa", "swooper"],
	"special": ["galoomba", "koopa", "spiny"]
}

const STAGE_HEIGHT_TILES: int = 24          # terrain columns extend down to this row
const SPAWN_EXCLUSION_DIST_SQ: int = 64     # (8 tiles)^2 — no enemy may spawn inside
const DRAGON_COIN_COUNT: int = 5            # exact per-stage dragon coin count


## Realize a full StageData Dictionary around a validated Tier 2 spine.
## Returns { ok: bool, stage_data: Dictionary, errors: Array[String] }.
static func realize_stage(spine: Dictionary, seed_val: int = 0) -> Dictionary:
	# --- Route gate: the spine must already be provably walkable. ---
	var verify := SpineScript.verify_spine_reachability(spine)
	if not (verify["ok"] as bool):
		return { "ok": false, "stage_data": {}, "errors": verify["errors"] as Array[String] }

	var errors: Array[String] = []
	var brief: Dictionary = spine.get("brief_snapshot", {}) as Dictionary
	var segments: Array = spine.get("segments", []) as Array
	if segments.is_empty():
		return { "ok": false, "stage_data": {}, "errors": ["spine has no segments"] }

	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:%s" % [seed_val, String(brief.get("stage_id", ""))]).hash()

	# Group spine segments by beat for anchor-driven placement.
	var beat_segs: Array = [[], [], [], []]
	for seg_any in segments:
		var seg := seg_any as Dictionary
		(beat_segs[int(seg["beat_index"])] as Array).append(seg)

	var spawn: Vector2i = spine["spawn_tile"] as Vector2i
	var midpoint_tile: Vector2i = spine["midpoint_tile"] as Vector2i
	var set_piece_tile: Vector2i = spine["set_piece_tile"] as Vector2i
	var callback_tile: Vector2i = spine["callback_tile"] as Vector2i
	var secret_branch_tile: Vector2i = spine["secret_branch_tile"] as Vector2i
	var goal_tile: Vector2i = spine["goal_tile"] as Vector2i

	# --- Biome mapping (Tier 1 names -> StageLoader names) ---
	var biome := String(BIOME_MAP.get(String(brief.get("biome", "meadow")), "plains"))
	var mechanic := String(brief.get("mechanic_to_teach", ""))
	var difficulty: Array = brief.get("difficulty_arc", [0.2, 0.4, 0.7, 1.0]) as Array

	# --- Route-preserving terrain: EVERY spine segment becomes a solid column ---
	var solids: Array = []
	var max_x := 0
	for seg_any in segments:
		var seg := seg_any as Dictionary
		var sx := int(seg["x_tile"])
		var sy := int(seg["y_tile"])
		var sw := int(seg["width_tiles"])
		solids.append([sx, sy, sw, maxi(STAGE_HEIGHT_TILES - sy, 1)])
		max_x = maxi(max_x, sx + sw)
	var size_tiles: Array = [max_x + 6, STAGE_HEIGHT_TILES]

	# --- Coin arcs over every gap (parabolic, reachable within jump envelope) ---
	var coins: Array = []
	for i in segments.size():
		var seg := segments[i] as Dictionary
		if i == 0:
			continue
		var prev := segments[i - 1] as Dictionary
		var prev_end := int(prev["x_tile"]) + int(prev["width_tiles"])
		var gap := int(seg["x_tile"]) - prev_end
		if gap < 1:
			continue
		var floor_y := mini(int(prev["y_tile"]), int(seg["y_tile"]))
		for gi in gap:
			var t := (float(gi) + 0.5) / float(gap)
			var arc_h := int(round(sin(t * PI) * 2.0))
			coins.append([prev_end + gi, floor_y - 1 - arc_h])

	# --- Signature props + blocks across the 4 beats (introduce/develop/twist/callback) ---
	var blocks: Array = []
	var one_ways: Array = []
	var props: Array = []
	for beat_i in 4:
		var beat_list := beat_segs[beat_i] as Array
		if beat_list.is_empty():
			continue
		var first_seg := beat_list[0] as Dictionary
		var bx := int(first_seg["x_tile"])
		var by := int(first_seg["y_tile"])
		var bw := int(first_seg["width_tiles"])
		match beat_i:
			0:  # introduce — brick row + bait question block teach the geometry
				blocks.append({"type": "brick", "tx": bx + 1, "ty": by - 4, "meta": {}})
				blocks.append({"type": "brick", "tx": bx + 2, "ty": by - 4, "meta": {}})
				blocks.append({"type": "question", "tx": bx + mini(4, bw - 1), "ty": by - 4, "meta": {"reward_type": "coin"}})
			1:  # develop — semisolid ledge route + power-up question block
				one_ways.append([bx + 1, by - 3, mini(3, bw - 1)])
				blocks.append({"type": "question", "tx": bx + mini(bw - 1, 5), "ty": by - 4, "meta": {"reward_type": "mushroom"}})
			2:  # twist / set piece — switch block on the set-piece platform
				blocks.append({"type": "on_off", "tx": int(set_piece_tile.x), "ty": int(set_piece_tile.y) - 4, "meta": {}})
			3:  # callback — reprise at the callback tile (turn block + question bait)
				blocks.append({"type": "turn", "tx": int(callback_tile.x) + 1, "ty": int(callback_tile.y) - 4, "meta": {}})
				blocks.append({"type": "question", "tx": int(callback_tile.x) + 3, "ty": int(callback_tile.y) - 4, "meta": {"reward_type": "coin"}})
		props.append({
			"kind": mechanic, "beat_role": String((first_seg as Dictionary)["beat_role"]),
			"tx": bx + maxi(1, bw / 2), "ty": by
		})

	# Secret hook dressing: vine block floating at the secret branch anchor.
	blocks.append({"type": "vine", "tx": int(secret_branch_tile.x), "ty": int(secret_branch_tile.y) - 3, "meta": {"block_type": "vine"}})

	# --- Exactly 5 dragon coins, one near the secret branch, spread across the route ---
	var dragon_positions: Array = [[int(secret_branch_tile.x), int(secret_branch_tile.y)]]
	var frac_targets: Array[float] = [0.18, 0.42, 0.68, 0.93]
	for f in frac_targets:
		var idx := clampi(int(f * float(segments.size())), 0, segments.size() - 1)
		var seg := segments[idx] as Dictionary
		var pos := [int(seg["x_tile"]) + int(seg["width_tiles"]) / 2, int(seg["y_tile"]) - 3]
		for existing in dragon_positions:
			if existing[0] == pos[0]:
				pos[0] = int(pos[0]) + 1
		dragon_positions.append(pos)
	var dragon_coins: Array = []
	for dp in dragon_positions:
		dragon_coins.append([int(dp[0]), int(dp[1])])

	# --- Biome-appropriate enemies, scaled by beat difficulty, spawn-safe ---
	var enemy_pool: Array = BIOME_ENEMIES.get(biome, ["galoomba"]) as Array
	var enemies: Array = []
	for beat_i in 4:
		var beat_list2 := beat_segs[beat_i] as Array
		var beat_diff := float(difficulty[beat_i])
		var target_count := 1 + int(floor(beat_diff * 3.0))  # 1..4 per beat
		var placed := 0
		for seg_any in beat_list2:
			if placed >= target_count:
				break
			var seg := seg_any as Dictionary
			var sw := int(seg["width_tiles"])
			if sw < 5:
				continue  # keep walkers off tiny perches
			var ex := int(seg["x_tile"]) + rng.randi_range(1, sw - 2)
			var ey := int(seg["y_tile"]) - 1
			var dx := ex - int(spawn.x)
			var dy := ey - int(spawn.y)
			if dx * dx + dy * dy < SPAWN_EXCLUSION_DIST_SQ:
				continue  # safe spawn exclusion zone (8 tiles)
			var etype := String(enemy_pool[rng.randi_range(0, enemy_pool.size() - 1)])
			var variant := ""
			if biome == "sky" and etype == "koopa" and rng.randf() < 0.5:
				variant = "paratroopa"
			elif etype == "galoomba" and rng.randf() < 0.25:
				variant = "red"
			enemies.append({"type": etype, "tx": ex, "ty": ey, "variant": variant})
			placed += 1

	# --- Beat summaries for the embedded intent brief (4 strings) ---
	var beat_sheet_brief: Array = brief.get("beat_sheet", []) as Array
	var beat_summaries: Array[String] = []
	for beat_any in beat_sheet_brief:
		var beat := beat_any as Dictionary
		beat_summaries.append(String(beat.get("summary", "")))

	var stage_data := {
		"id": String(brief.get("stage_id", "ai_generated_stage")),
		"display_name": String(brief.get("display_name", "AI Frontier Stage")),
		"world": 10,  # AI Frontier campaign world
		"biome": biome,
		"size_tiles": size_tiles,
		"spawn": [int(spawn.x), int(spawn.y)],
		"spawns": { "default": [int(spawn.x), int(spawn.y)] },
		"solids": solids,
		"one_ways": one_ways,
		"blocks": blocks,
		"coins": coins,
		"dragon_coins": dragon_coins,
		"enemies": enemies,
		"midpoint": [int(midpoint_tile.x), int(midpoint_tile.y)],
		"goal_post": [int(goal_tile.x), int(goal_tile.y)],
		"intent_brief": {
			"mechanic_to_teach": mechanic,
			"beat_sheet": beat_summaries,
			"signature_set_piece": String(brief.get("signature_set_piece", "")),
			"callback": String(brief.get("callback", "")),
			"absurdity_twist": String(brief.get("absurdity_twist", ""))
		},
		"generation_meta": {
			"seed": seed_val,
			"spine_segments_count": segments.size(),
			"mechanic_to_teach": mechanic,
			"set_piece_tile": [int(set_piece_tile.x), int(set_piece_tile.y)],
			"callback_tile": [int(callback_tile.x), int(callback_tile.y)],
			"signature_props": props
		}
	}

	# --- Final quality gate: must be 100% StageLoader-valid. ---
	var load_errors := LoaderScript.validate_stage_data(stage_data)
	for err in load_errors:
		errors.append(String(err))
	if not errors.is_empty():
		return { "ok": false, "stage_data": {}, "errors": errors }

	return { "ok": true, "stage_data": stage_data, "errors": [] as Array[String] }