extends SceneTree

## M61 — World 3 campaign content test (Vanilla Dome & friends): all eight
## StageData JSONs validate, carry rich 4-beat intent briefs, instantiate
## cleanly, and wire the Red Switch Palace secret, Reznor fortress boss,
## Lemmy pipe-decoy castle boss, and the W2->W3->W4 overworld chain.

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
	print("FAIL: M61 — ", message)
	_ok = false

# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var loader_script: GDScript = load(LOADER_PATH) as GDScript
	if loader_script == null:
		_fail("could not load stage_loader.gd")
		_finish()
		return

	# --- manifest registry sanity ---
	var world3: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(3)
	if world3.size() != 8:
		_fail("world 3 should register exactly 8 stages, got %d" % world3.size())
	var paths: Array[String] = []
	for row in world3:
		paths.append(str((row as Dictionary).get("file", "")))

	# --- every World 3 stage JSON loads + validates ---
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
		_fail("expected 8 valid World 3 stage dicts, got %d" % loaded.size())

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
	for id in ["w3_1_vanilla_dome", "w3_2_crystal_lake", "w3_3_lava_raft",
			"w3_4_sky_bridge", "w3_5_secret_cavern"]:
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

	# --- secret exit wiring into the Red Switch Palace ---
	for id in ["w3_1_vanilla_dome", "w3_2_crystal_lake"]:
		var se: Variant = (loaded.get(id, {}) as Dictionary).get("secret_exit")
		if not (se is Dictionary) or str((se as Dictionary).get("target_area", "")) != "w3_red_palace":
			_fail("%s secret_exit must target w3_red_palace" % id)

	# --- Red Switch Palace: giant red switch + goal post ---
	var palace: Dictionary = loaded.get("w3_red_palace", {})
	var found_giant := false
	for entry in palace.get("blocks", []):
		var blk: Dictionary = entry
		if str(blk.get("type", "")) == "switch_palace":
			var meta: Variant = blk.get("meta", {})
			if meta is Dictionary and str((meta as Dictionary).get("palace_color", "")) == "red" \
					and bool((meta as Dictionary).get("is_giant_switch", false)):
				found_giant = true
	if not found_giant:
		_fail("w3_red_palace missing giant red switch_palace block")
	if not (palace.get("goal_post") is Array):
		_fail("w3_red_palace missing goal_post")

	# --- Vanilla Fortress: Thwomp/Dry Bones garrison + Reznor wheel boss ---
	var fortress: Dictionary = loaded.get("w3_fortress_1", {})
	var has_thwomp := false
	var has_dry_bones := false
	for entry in fortress.get("enemies", []):
		var e: Dictionary = entry
		if str(e.get("type", "")) == "castle":
			match str(e.get("variant", "")):
				"thwomp":
					has_thwomp = true
				"dry_bones":
					has_dry_bones = true
	if not has_thwomp or not has_dry_bones:
		_fail("w3_fortress_1 must garrison both Thwomps and Dry Bones")
	var fboss: Variant = fortress.get("boss")
	if not (fboss is Dictionary) or str((fboss as Dictionary).get("type", "")) != "reznor" \
			or int((fboss as Dictionary).get("tx", -1)) != 86 \
			or int((fboss as Dictionary).get("ty", -1)) != 22 \
			or str((fboss as Dictionary).get("archetype", "")) != "wheel":
		_fail("w3_fortress_1 boss config wrong/missing (reznor @ 86,22 wheel)")
	if not (fortress.get("midpoint") is Array):
		_fail("w3_fortress_1 missing midpoint")

	# --- Lemmy Castle: pipe_decoy koopaling_b boss + midpoint ---
	var castle: Dictionary = loaded.get("w3_castle_3", {})
	var cboss: Variant = castle.get("boss")
	if not (cboss is Dictionary) or str((cboss as Dictionary).get("type", "")) != "koopaling_b" \
			or int((cboss as Dictionary).get("tx", -1)) != 88 \
			or int((cboss as Dictionary).get("ty", -1)) != 26 \
			or str((cboss as Dictionary).get("archetype", "")) != "pipe_decoy":
		_fail("w3_castle_3 boss config wrong/missing (koopaling_b @ 88,26 pipe_decoy)")
	if not (castle.get("midpoint") is Array):
		_fail("w3_castle_3 missing midpoint")

	# --- overworld graph: W2 castle -> W3 chain -> W4 ---
	var world2: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(2)
	var w2_to_w3 := false
	for row in world2:
		if str((row as Dictionary).get("stage_id", "")) == "w2_castle_2" \
				and ((row as Dictionary).get("edges", []) as Array).has("ow_w3_1"):
			w2_to_w3 = true
	if not w2_to_w3:
		_fail("W2 castle must connect to ow_w3_1")

	# Full chain reachability from ow_w3_1 to ow_w4_1.
	var node_edges: Dictionary = {}
	for row in world3:
		node_edges[str((row as Dictionary).get("overworld_node", ""))] \
			= (row as Dictionary).get("edges", [])
	var frontier: Array[String] = ["ow_w3_1"]
	var seen: Dictionary = {"ow_w3_1": true}
	var reached_w4 := false
	while not frontier.is_empty() and not reached_w4:
		var node: String = frontier.pop_back()
		var edges_raw: Variant = node_edges.get(node, [])
		if not (edges_raw is Array):
			continue
		for edge in (edges_raw as Array):
			var next_node := str(edge)
			if next_node == "ow_w4_1":
				reached_w4 = true
				break
			if not seen.has(next_node):
				seen[next_node] = true
				frontier.append(next_node)
	if not reached_w4:
		_fail("W3 overworld chain must reach ow_w4_1 from ow_w3_1")

	_finish()

func _finish() -> void:
	if _ok:
		print("PASS: M61")
	quit(0 if _ok else 1)