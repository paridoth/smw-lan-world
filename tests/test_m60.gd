extends SceneTree

## M60 — World 2 campaign content test (Donut Highlands): all eight StageData
## JSONs validate, carry rich intent briefs, instantiate cleanly, and wire the
## ghost-house secret warp, giant Green Switch, and Morton Castle boss config.

const LOADER_PATH := "res://scripts/world/stage_loader.gd"
const MANIFEST_SCRIPT: GDScript = preload("res://scripts/campaign/campaign_manifest.gd")

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle one frame before building/verifying.
func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	_frames += 1
	if _frames < 2:
		return false
	_ran = true
	_run_tests()
	return true

# ------------------------------------------------------------------ helpers

func _fail(message: String) -> void:
	print("FAIL: M60 — ", message)
	_ok = false

# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var loader_script: GDScript = load(LOADER_PATH) as GDScript
	if loader_script == null:
		_fail("could not load stage_loader.gd")
		_finish()
		return

	# --- manifest registry sanity ---
	var world2: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(2)
	if world2.size() != 8:
		_fail("world 2 should register exactly 8 stages, got %d" % world2.size())
	var paths: Array[String] = []
	for row in world2:
		paths.append(str((row as Dictionary).get("file", "")))

	# --- every World 2 stage JSON loads + validates ---
	var loaded: Dictionary = {}
	for path in paths:
		var data: Dictionary = loader_script.load_stage_json(path)
		if data.is_empty():
			_fail("stage JSON failed to load: " + path)
			continue
		loaded[str(data.get("id", ""))] = data
		var errors: Array[String] = loader_script.validate_stage_data(data)
		if not errors.is_empty():
			_fail("validation errors in %s: %s" % [path, str(errors)])

	if loaded.size() != 8:
		_fail("expected 8 valid World 2 stage dicts, got %d" % loaded.size())

	# --- intent brief richness (4 beats) for all 8 stages ---
	for id in loaded:
		var data: Dictionary = loaded[id]
		var brief: Variant = data.get("intent_brief", {})
		if not (brief is Dictionary) or (brief as Dictionary).is_empty():
			_fail("%s missing intent_brief" % id)
			continue
		var b: Dictionary = brief
		if str(b.get("mechanic_to_teach", "")).is_empty() \
				or str(b.get("signature_set_piece", "")).is_empty() \
				or str(b.get("callback", "")).is_empty() \
				or (b.get("beat_sheet", []) as Array).size() != 4:
			_fail("%s intent_brief incomplete" % id)

	# --- normal stages: 5 dragon coins, midpoint, goal post ---
	for id in ["w2_1_donut_plains", "w2_2_donut_subterranean", "w2_3_donut_bridges", "w2_5_donut_chasm"]:
		var data: Dictionary = loaded.get(id, {})
		if (data.get("dragon_coins", []) as Array).size() != 5:
			_fail("%s should have exactly 5 dragon coins" % id)
		if not (data.get("midpoint") is Array):
			_fail("%s missing midpoint" % id)
		if not (data.get("goal_post") is Array):
			_fail("%s missing goal_post" % id)

	# --- instantiate every stage cleanly (zero errors) ---
	for path in paths:
		var data: Dictionary = loader_script.load_stage_json(path)
		if data.is_empty():
			continue
		var stage: Node2D = loader_script.instantiate_stage(data, Vector2.ZERO)
		if stage == null:
			_fail("instantiate_stage returned null for %s" % str(data.get("id", "?")))
			continue
		root.add_child(stage)
		stage.free()

	# --- secret exit wiring ---
	var ghost: Dictionary = loaded.get("w2_ghost_house_1", {})
	var gse: Variant = ghost.get("secret_exit")
	if not (gse is Dictionary) or str((gse as Dictionary).get("target_area", "")) != "w2_4_donut_secret":
		_fail("w2_ghost_house_1 secret_exit must target w2_4_donut_secret")
	for id in ["w2_1_donut_plains", "w2_2_donut_subterranean"]:
		var se: Variant = (loaded.get(id, {}) as Dictionary).get("secret_exit")
		if not (se is Dictionary) or str((se as Dictionary).get("target_area", "")) != "w2_green_palace":
			_fail("%s secret_exit must target w2_green_palace" % id)

	# --- Green Switch Palace giant green switch + goal post ---
	var palace: Dictionary = loaded.get("w2_green_palace", {})
	var found_giant := false
	for entry in palace.get("blocks", []):
		var blk: Dictionary = entry
		if str(blk.get("type", "")) == "switch_palace":
			var meta: Variant = blk.get("meta", {})
			if meta is Dictionary and str((meta as Dictionary).get("palace_color", "")) == "green" \
					and bool((meta as Dictionary).get("is_giant_switch", false)):
				found_giant = true
	if not found_giant:
		_fail("w2_green_palace missing giant green switch_palace block")
	if not (palace.get("goal_post") is Array):
		_fail("w2_green_palace missing goal_post")

	# --- Morton Castle boss + midpoint ---
	var castle: Dictionary = loaded.get("w2_castle_2", {})
	var boss: Variant = castle.get("boss")
	if not (boss is Dictionary) or str((boss as Dictionary).get("type", "")) != "koopaling_a" \
			or int((boss as Dictionary).get("tx", -1)) != 88 \
			or int((boss as Dictionary).get("ty", -1)) != 26 \
			or str((boss as Dictionary).get("archetype", "")) != "climber":
		_fail("w2_castle_2 boss config wrong/missing")
	if not (castle.get("midpoint") is Array):
		_fail("w2_castle_2 missing midpoint")

	# --- overworld graph: W1 castle -> W2 -> W3 ---
	var world1: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(1)
	var w1_castle_edges: Array = []
	for row in world1:
		if str((row as Dictionary).get("stage_id", "")) == "w1_castle":
			w1_castle_edges = (row as Dictionary).get("edges", [])
	if not w1_castle_edges.has("ow_w2_1"):
		_fail("W1 castle must connect to ow_w2_1")
	var w3_reachable := false
	for row in world2:
		var edges: Array = (row as Dictionary).get("edges", [])
		if edges.has("ow_w3_1"):
			w3_reachable = true
	if not w3_reachable:
		_fail("World 2 must connect to ow_w3_1 for the W3 handoff")

	_finish()

func _finish() -> void:
	if _ok:
		print("PASS: M60")
	quit(0 if _ok else 1)