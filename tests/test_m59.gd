extends SceneTree

## M59 — World 1 campaign content test: all six StageData JSONs validate,
## carry rich intent briefs, instantiate cleanly, and wire the secret exit,
## giant Yellow Switch, and Iggy Castle boss config.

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
	print("FAIL: M59 — ", message)
	_ok = false

# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var loader_script: GDScript = load(LOADER_PATH) as GDScript
	if loader_script == null:
		_fail("could not load stage_loader.gd")
		_finish()
		return

	# --- manifest registry sanity ---
	var world1: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(1)
	if world1.size() != 6:
		_fail("world 1 should register exactly 6 stages, got %d" % world1.size())
	var paths: Array[String] = MANIFEST_SCRIPT.get_all_stage_paths()
	if paths.size() < 6:
		_fail("expected at least the 6 World 1 stage paths, got %d" % paths.size())

	# --- every stage JSON loads + validates ---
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

	var world1_ids: Array[String] = []
	for row in world1:
		world1_ids.append(str((row as Dictionary).get("stage_id", "")))
	for id in world1_ids:
		if not loaded.has(id):
			_fail("missing World 1 stage: %s" % id)

	# --- intent brief richness + per-stage contract ---
	for id in loaded:
		var data: Dictionary = loaded[id]
		var brief: Variant = data.get("intent_brief", {})
		if not (brief is Dictionary) or (brief as Dictionary).is_empty():
			_fail("%s missing intent_brief" % id)
			continue
		var b: Dictionary = brief
		if str(b.get("mechanic_to_teach", "")).is_empty() \
				or str(b.get("signature_set_piece", "")).is_empty() \
				or (b.get("beat_sheet", []) as Array).size() != 4:
			_fail("%s intent_brief incomplete" % id)

	# --- normal stages: 5 dragon coins, midpoint, goal post ---
	for id in ["w1_1", "w1_2", "w1_3", "w1_4"]:
		var data: Dictionary = loaded.get(id, {})
		if (data.get("dragon_coins", []) as Array).size() != 5:
			_fail("%s should have exactly 5 dragon coins" % id)
		if not (data.get("midpoint") is Array):
			_fail("%s missing midpoint" % id)
		if not (data.get("goal_post") is Array):
			_fail("%s missing goal_post" % id)

	# --- instantiate every stage cleanly ---
	for path in paths:
		var data: Dictionary = loader_script.load_stage_json(path)
		if data.is_empty():
			continue
		var stage: Node2D = loader_script.instantiate_stage(data, Vector2.ZERO)
		if stage == null:
			_fail("instantiate_stage returned null for %s" % str(data.get("id", "?")))
			continue
		root.add_child(stage)
		var counts: Dictionary = stage.get_meta("spawn_counts", {})
		if int(counts.get("blocks", 0)) < 1 and str(data.get("id", "")) != "w1_castle":
			_fail("%s instantiated without any blocks" % str(data.get("id", "?")))
		stage.free()

	# --- Pipe Garden secret exit ---
	var pipe: Dictionary = loaded.get("w1_4", {})
	var se: Variant = pipe.get("secret_exit")
	if not (se is Dictionary) or str((se as Dictionary).get("target_area", "")) != "w1_yellow_palace" \
			or not ((se as Dictionary).has("key_tx") and (se as Dictionary).has("keyhole_tx")):
		_fail("w1_4 secret_exit misconfigured")

	# --- Yellow Switch Palace giant switch block ---
	var palace: Dictionary = loaded.get("w1_yellow_palace", {})
	var found_giant := false
	for entry in palace.get("blocks", []):
		var blk: Dictionary = entry
		if str(blk.get("type", "")) == "switch_palace":
			var meta: Dictionary = blk.get("meta", {})
			if str(meta.get("palace_color", "")) == "yellow" and bool(meta.get("is_giant_switch", false)):
				found_giant = true
	if not found_giant:
		_fail("w1_yellow_palace missing giant yellow switch_palace block")
	if not (palace.get("goal_post") is Array):
		_fail("w1_yellow_palace missing goal_post")

	# --- Iggy Castle boss + midpoint, no goal post ---
	var castle: Dictionary = loaded.get("w1_castle", {})
	var boss: Variant = castle.get("boss")
	if not (boss is Dictionary) or str((boss as Dictionary).get("type", "")) != "koopaling_a" \
			or str((boss as Dictionary).get("archetype", "")) != "tilter":
		_fail("w1_castle boss config wrong/missing")
	if not (castle.get("midpoint") is Array):
		_fail("w1_castle missing midpoint")

	_finish()

func _finish() -> void:
	if _ok:
		print("PASS: M59")
	quit(0 if _ok else 1)