extends SceneTree

## M62 — World 4 campaign content test (Twin Bridges & Skyways): all seven
## StageData JSONs validate, carry rich 4-beat intent briefs, instantiate
## cleanly, and wire the Cheese Bridge secret exit to Soda Lake, the Reznor
## sky fortress boss, Ludwig's fire_spinner duel, and the W3->W4->W5 chain.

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
	print("FAIL: M62 — ", message)
	_ok = false

# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var loader_script: GDScript = load(LOADER_PATH) as GDScript
	if loader_script == null:
		_fail("could not load stage_loader.gd")
		_finish()
		return

	# --- manifest registry sanity ---
	var world4: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(4)
	if world4.size() != 7:
		_fail("world 4 should register exactly 7 stages, got %d" % world4.size())
	var paths: Array[String] = []
	for row in world4:
		paths.append(str((row as Dictionary).get("file", "")))

	# --- every World 4 stage JSON loads + validates ---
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

	if loaded.size() != 7:
		_fail("expected 7 valid World 4 stage dicts, got %d" % loaded.size())

	# --- intent brief richness (4 beats) for all 7 stages ---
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
	for id in ["w4_1_butter_bridge", "w4_2_cheese_bridge", "w4_3_cookie_mountain",
			"w4_4_butter_bridge_2", "w4_5_soda_lake"]:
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

	# --- Cheese Bridge secret exit -> Soda Lake ---
	var cheese: Dictionary = loaded.get("w4_2_cheese_bridge", {})
	var se: Variant = cheese.get("secret_exit")
	if not (se is Dictionary) or str((se as Dictionary).get("target_area", "")) != "w4_5_soda_lake":
		_fail("w4_2_cheese_bridge secret_exit must target w4_5_soda_lake")

	# --- Sky Fortress: Thwomp/Bony Beetle garrison + Reznor wheel boss ---
	var fortress: Dictionary = loaded.get("w4_sky_fortress", {})
	var has_thwomp := false
	var has_bony := false
	for entry in fortress.get("enemies", []):
		var e: Dictionary = entry
		if str(e.get("type", "")) == "castle":
			match str(e.get("variant", "")):
				"thwomp":
					has_thwomp = true
				"bony_beetle":
					has_bony = true
	if not has_thwomp or not has_bony:
		_fail("w4_sky_fortress must garrison both Thwomps and Bony Beetles")
	var fboss: Variant = fortress.get("boss")
	if not (fboss is Dictionary) or str((fboss as Dictionary).get("type", "")) != "reznor" \
			or int((fboss as Dictionary).get("tx", -1)) != 86 \
			or int((fboss as Dictionary).get("ty", -1)) != 22 \
			or str((fboss as Dictionary).get("archetype", "")) != "wheel":
		_fail("w4_sky_fortress boss config wrong/missing (reznor @ 86,22 wheel)")
	if not (fortress.get("midpoint") is Array):
		_fail("w4_sky_fortress missing midpoint")

	# --- Ludwig Castle: fire_spinner koopaling_b boss + midpoint ---
	var castle: Dictionary = loaded.get("w4_castle_4", {})
	var cboss: Variant = castle.get("boss")
	if not (cboss is Dictionary) or str((cboss as Dictionary).get("type", "")) != "koopaling_b" \
			or int((cboss as Dictionary).get("tx", -1)) != 88 \
			or int((cboss as Dictionary).get("ty", -1)) != 26 \
			or str((cboss as Dictionary).get("archetype", "")) != "fire_spinner":
		_fail("w4_castle_4 boss config wrong/missing (koopaling_b @ 88,26 fire_spinner)")
	if not (castle.get("midpoint") is Array):
		_fail("w4_castle_4 missing midpoint")

	# --- overworld graph: W3 castle -> W4 chain -> W5 ---
	var world3: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(3)
	var w3_to_w4 := false
	for row in world3:
		if str((row as Dictionary).get("stage_id", "")) == "w3_castle_3" \
				and ((row as Dictionary).get("edges", []) as Array).has("ow_w4_1"):
			w3_to_w4 = true
	if not w3_to_w4:
		_fail("W3 castle must connect to ow_w4_1")

	# Full chain reachability from ow_w4_1 to ow_w5_1, including the
	# Cheese Bridge secret edge into Soda Lake.
	var node_edges: Dictionary = {}
	for row in world4:
		node_edges[str((row as Dictionary).get("overworld_node", ""))] \
			= (row as Dictionary).get("edges", [])
	var frontier: Array[String] = ["ow_w4_1"]
	var seen: Dictionary = {"ow_w4_1": true}
	var reached_soda := false
	var reached_w5 := false
	while not frontier.is_empty():
		var node: String = frontier.pop_back()
		var edges_raw: Variant = node_edges.get(node, [])
		if not (edges_raw is Array):
			continue
		for edge in (edges_raw as Array):
			var next_node := str(edge)
			if next_node == "ow_w4_5":
				reached_soda = true
			elif next_node == "ow_w5_1":
				reached_w5 = true
			if not seen.has(next_node):
				seen[next_node] = true
				frontier.append(next_node)
	if not reached_soda:
		_fail("W4 chain must reach ow_w4_5 (Soda Lake) from Cheese Bridge")
	if not reached_w5:
		_fail("W4 overworld chain must reach ow_w5_1 from ow_w4_1")

	_finish()

func _finish() -> void:
	if _ok:
		print("PASS: M62")
	quit(0 if _ok else 1)