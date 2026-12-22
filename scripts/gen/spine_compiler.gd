extends RefCounted
class_name SpineCompiler
## M86 — Tier 2: Deterministic Spine Compiler with Exact SMW Physics Envelopes.
## Compiles a Tier 1 IntentBrief into a GUARANTEED-WALKABLE traversal spine
## BEFORE any tiles or enemies are placed by Tier 3 (StageRealizer). Every gap
## and step obeys exact SMW jump-physics envelopes so the route is playable
## by construction.

const IntentBriefScript := preload("res://scripts/gen/intent_brief_schema.gd")

# --- Exact SMW tile physics envelope constants (16px tiles) ---
const TILE_SIZE: int = 16
const MAX_WALK_GAP_TILES: int = 4      # max gap clearable with a standing/walk jump
const MAX_RUN_GAP_TILES: int = 7       # max gap clearable with a full run jump
const MAX_STEP_UP_TILES: int = 3       # safe single-jump climb <= 3 tiles (4 needs run jump/springboard)
const MAX_SAFE_DROP_TILES: int = 10    # max fall the route guarantees without damage risk
const GROUND_Y_MIN_TILE: int = 6       # highest elevation used for spine ground rows
const GROUND_Y_MAX_TILE: int = 13      # lowest safe ground row before a pit


## Compile a validated IntentBrief into a deterministic traversal spine.
## Returns { ok: bool, spine: Dictionary, errors: Array[String] }.
static func compile_spine(brief: Dictionary, seed_val: int = 0) -> Dictionary:
	# --- Tier 1 validation gate ---
	var validation := IntentBriefScript.validate_brief(brief)
	if not (validation["ok"] as bool):
		return { "ok": false, "spine": {}, "errors": validation["errors"] as Array[String] }

	# Deterministic RNG seeded from seed + stage id so distinct briefs differ
	# but the same brief+seed always yields byte-identical segments.
	var rng := RandomNumberGenerator.new()
	var seed_key := ("%d:%s" % [seed_val, String(brief.get("stage_id", ""))]).hash()
	rng.seed = seed_key

	var difficulty: Array = brief["difficulty_arc"] as Array
	var beat_sheet: Array = brief["beat_sheet"] as Array

	var segments: Array[Dictionary] = []
	var beats_out: Array[Dictionary] = []

	var current_x: int = 2                     # first platform starts a little in from 0
	var prev_y: int = GROUND_Y_MAX_TILE        # start on the lowest safe ground row
	var beat_start_indices: Array[int] = [0, 0, 0, 0]

	for beat_i in 4:
		var beat := beat_sheet[beat_i] as Dictionary
		var role := String(beat["role"])
		var target_len: int = int(beat["target_length_tiles"])
		var beat_difficulty := float(difficulty[beat_i])

		# Physics envelope for this beat's jumps, driven by difficulty.
		var gap_cap: int = MAX_WALK_GAP_TILES if beat_difficulty < 0.55 else MAX_RUN_GAP_TILES

		var laid := 0
		var seg_in_beat := 0
		var beat_start_x := -1
		var beat_end_x := 0
		while laid < target_len:
			var width := rng.randi_range(4, 12)
			var gap := 0
			if not segments.is_empty():
				gap = rng.randi_range(2, gap_cap)
				current_x += gap

			# Vertical placement inside the safe envelope.
			var y_tile := prev_y
			if not segments.is_empty():
				var delta := rng.randi_range(-MAX_STEP_UP_TILES, MAX_SAFE_DROP_TILES)
				y_tile = clampi(prev_y + delta, GROUND_Y_MIN_TILE, GROUND_Y_MAX_TILE)

			var seg := {
				"index": segments.size(),
				"beat_index": beat_i,
				"beat_role": role,
				"x_tile": current_x,
				"y_tile": y_tile,
				"width_tiles": width,
				"gap_before_tiles": gap,
				"delta_y_before_tiles": y_tile - prev_y if not segments.is_empty() else 0,
				"requires_run": gap > MAX_WALK_GAP_TILES,
				"set_piece_anchor": false
			}
			if seg_in_beat == 0:
				beat_start_indices[beat_i] = segments.size()
				beat_start_x = current_x
				if beat_i == 2:
					seg["set_piece_anchor"] = true  # set piece lands on the twist beat's first platform
			segments.append(seg)

			if beat_i == 0 and seg_in_beat == 0:
				pass  # spawn anchors to segment 0 later

			current_x += width
			prev_y = y_tile
			beat_end_x = current_x  # end of last platform in this beat
			laid += gap + width
			seg_in_beat += 1

		beats_out.append({
			"start_x": beat_start_x,
			"end_x": beat_end_x,
			"role": role,
			"difficulty": float(difficulty[beat_i])
		})

	var total_width: int = 0
	for seg in segments:
		total_width += int(seg["gap_before_tiles"]) + int(seg["width_tiles"])

	# --- Guaranteed landmark anchors (all strictly left-to-right) ---
	var seg0 := segments[0] as Dictionary
	var spawn_tile := Vector2i(int(seg0["x_tile"]) + int(seg0["width_tiles"]) / 2, int(seg0["y_tile"]) - 1)

	var beat1_first := segments[beat_start_indices[1]] as Dictionary
	var midpoint_tile := Vector2i(int(beat1_first["x_tile"]), int(beat1_first["y_tile"]) - 1)

	var twist_seg := segments[beat_start_indices[2]] as Dictionary
	var set_piece_tile := Vector2i(int(twist_seg["x_tile"]) + int(twist_seg["width_tiles"]) / 2, int(twist_seg["y_tile"]) - 1)

	# Callback sits inside the climax beat (last beat), on a later platform.
	var climax_segs_start: int = beat_start_indices[3]
	var climax_seg := segments[mini(climax_segs_start + 2, segments.size() - 1)] as Dictionary
	var callback_tile := Vector2i(int(climax_seg["x_tile"]) + 1, int(climax_seg["y_tile"]) - 1)

	# Optional elevated off-spine anchor for the secret hook: floats above the midpoint platform.
	var secret_branch_tile := Vector2i(midpoint_tile.x + 3, maxi(midpoint_tile.y - 4, GROUND_Y_MIN_TILE))

	var last_seg := segments[segments.size() - 1] as Dictionary
	var goal_tile := Vector2i(int(last_seg["x_tile"]) + int(last_seg["width_tiles"]) / 2, int(last_seg["y_tile"]) - 1)

	var spine := {
		"segments": segments,
		"total_width_tiles": total_width,
		"beats": beats_out,
		"spawn_tile": spawn_tile,
		"midpoint_tile": midpoint_tile,
		"set_piece_tile": set_piece_tile,
		"callback_tile": callback_tile,
		"secret_branch_tile": secret_branch_tile,
		"goal_tile": goal_tile,
		"brief_snapshot": brief.duplicate(true)
	}

	return { "ok": true, "spine": spine, "errors": [] as Array[String] }


## Walk every consecutive segment pair and verify the route is playable by
## construction: gaps within run-jump envelope, step-ups within single-jump
## climb, no overlaps, and landmarks standing on solid spine segments.
## Returns { ok: bool, max_gap_tiles: int, max_step_up_tiles: int, errors: Array[String] }.
static func verify_spine_reachability(spine: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var max_gap := 0
	var max_step_up := 0

	var segments_any: Array = spine.get("segments", []) as Array
	if (segments_any as Array).is_empty():
		errors.append("spine has no segments")
		return { "ok": false, "max_gap_tiles": 0, "max_step_up_tiles": 0, "errors": errors }

	for i in segments_any.size():
		var seg := segments_any[i] as Dictionary
		var gap := int(seg.get("gap_before_tiles", -1))
		if i == 0:
			if gap != 0:
				errors.append("segment 0 must have gap_before_tiles == 0")
			continue
		var prev := segments_any[i - 1] as Dictionary
		var prev_end_x: int = int(prev["x_tile"]) + int(prev["width_tiles"])
		var actual_gap: int = int(seg["x_tile"]) - prev_end_x

		if gap != actual_gap:
			errors.append("segment %d gap_before_tiles=%d mismatches geometry gap=%d" % [i, gap, actual_gap])
		if actual_gap < 0:
			errors.append("segments %d and %d overlap (gap=%d)" % [i - 1, i, actual_gap])
		if actual_gap > MAX_RUN_GAP_TILES:
			errors.append("segment %d gap=%d exceeds MAX_RUN_GAP_TILES=%d" % [i, actual_gap, MAX_RUN_GAP_TILES])
		max_gap = maxi(max_gap, actual_gap)

		var step_up: int = int(prev["y_tile"]) - int(seg["y_tile"])  # positive == climbing
		if step_up > MAX_STEP_UP_TILES:
			errors.append("segment %d step-up=%d exceeds MAX_STEP_UP_TILES=%d" % [i, step_up, MAX_STEP_UP_TILES])
		var drop: int = int(seg["y_tile"]) - int(prev["y_tile"])     # positive == falling
		if drop > MAX_SAFE_DROP_TILES:
			errors.append("segment %d drop=%d exceeds MAX_SAFE_DROP_TILES=%d" % [i, drop, MAX_SAFE_DROP_TILES])
		max_step_up = maxi(max_step_up, step_up)

	# Landmarks must stand on solid spine segments (spawn/midpoint/goal required).
	var anchors := {
		"spawn_tile": spine.get("spawn_tile"),
		"midpoint_tile": spine.get("midpoint_tile"),
		"goal_tile": spine.get("goal_tile")
	}
	for key in anchors:
		var anchor = anchors[key]
		if typeof(anchor) != TYPE_VECTOR2I:
			errors.append("anchor '%s' missing or not a Vector2i" % key)
			continue
		var pos: Vector2i = anchor as Vector2i
		var on_solid := false
		for seg in segments_any:
			var s := seg as Dictionary
			if pos.x >= int(s["x_tile"]) and pos.x < int(s["x_tile"]) + int(s["width_tiles"]) and pos.y == int(s["y_tile"]) - 1:
				on_solid = true
				break
		if not on_solid:
			errors.append("anchor '%s' %s does not stand on any spine segment" % [key, str(pos)])

	var ok := errors.is_empty()
	return { "ok": ok, "max_gap_tiles": max_gap, "max_step_up_tiles": max_step_up, "errors": errors }