extends SceneTree

## M63 — World 5 campaign content test (Forest of Illusion): all eight
## StageData JSONs validate, carry rich 4-beat intent briefs, instantiate
## cleanly, and wire the iconic looping overworld — plus secret exits into
## the Ghost House, Blue Switch Palace, Forest Secret Area, and Roy Castle
## onward to World 6.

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
	print("FAIL: M63 — ", message)
	_ok = false

# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var loader_script: GDScript = load(LOADER_PATH) as GDScript
	if loader_script == null:
		_fail("could not load stage_loader.gd")
		_finish()
		return

	# --- manifest registry sanity ---
	var world5: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(5)
	if world5.size() != 8:
		_fail("world 5 should register exactly 8 stages, got %d" % world5.size())
	var paths: Array[String] = []
	for row in world5:
		paths.append(str((row as Dictionary).get("file", "")))

	# --- every World 5 stage JSON loads + validates ---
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
		_fail("expected 8 valid World 5 stage dicts, got %d" % loaded.size())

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
	for id in ["w5_1_forest_1", "w5_2_forest_lake", "w5_3_forest_hollow", "w5_4_forest_canopy"]:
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

	# --- the loop-breaking secret exit chain (JSON side) ---
	var secret_targets := {
		"w5_1_forest_1": "w5_ghost_house_2",
		"w5_2_forest_lake": "w5_blue_palace",
		"w5_3_forest_hollow": "w5_5_forest_secret",
		"w5_4_forest_canopy": "w5_castle_5",
		"w5_ghost_house_2": "w5_4_forest_canopy",
	}
	for id in secret_targets:
		var data: Dictionary = loaded.get(id, {})
		var se: Variant = data.get("secret_exit")
		if not (se is Dictionary) \
				or str((se as Dictionary).get("target_area", "")) != str(secret_targets[id]):
			_fail("%s secret_exit must target %s" % [id, str(secret_targets[id])])

	# --- Forest of Illusion 1: Wigglers + secret exit presence ---
	var forest1: Dictionary = loaded.get("w5_1_forest_1", {})
	var has_wiggler := false
	for entry in forest1.get("enemies", []):
		if str((entry as Dictionary).get("type", "")) == "wiggler":
			has_wiggler = true
	if not has_wiggler:
		_fail("w5_1_forest_1 must garrison Wigglers")

	# --- Forest Lake: urchin + rip van fish maze ---
	var lake: Dictionary = loaded.get("w5_2_forest_lake", {})
	var has_urchin := false
	var has_rvf := false
	for entry in lake.get("enemies", []):
		match str((entry as Dictionary).get("variant", "")):
			"urchin":
				has_urchin = true
			"rip_van_fish":
				has_rvf = true
	if not has_urchin or not has_rvf:
		_fail("w5_2_forest_lake must mix Urchins and Rip Van Fish")

	# --- Hollow Woods: piranha pipes + galoomba/koopa patrol ---
	var hollow: Dictionary = loaded.get("w5_3_forest_hollow", {})
	var has_piranha := false
	var has_ground := false
	for entry in hollow.get("enemies", []):
		match str((entry as Dictionary).get("type", "")):
			"piranha_plant":
				has_piranha = true
			"galoomba", "koopa":
				has_ground = true
	if not has_piranha or not has_ground:
		_fail("w5_3_forest_hollow must pair Piranha Plants with Galoomba/Koopa")

	# --- Canopy Run: Lakitu + Bullet Bills ---
	var canopy: Dictionary = loaded.get("w5_4_forest_canopy", {})
	var has_lakitu := false
	var has_bill := false
	for entry in canopy.get("enemies", []):
		match str((entry as Dictionary).get("type", "")):
			"lakitu":
				has_lakitu = true
			"bullet_bill":
				has_bill = true
	if not has_lakitu or not has_bill:
		_fail("w5_4_forest_canopy must field Lakitu and Bullet Bills")

	# --- Ghost House 2: Boo rings + Big Boo Boss + secret exit ---
	var ghost: Dictionary = loaded.get("w5_ghost_house_2", {})
	var has_boo_ring := false
	for entry in ghost.get("enemies", []):
		if str((entry as Dictionary).get("variant", "")) == "boo_ring":
			has_boo_ring = true
	if not has_boo_ring:
		_fail("w5_ghost_house_2 must stage Boo rings")
	var gboss: Variant = ghost.get("boss")
	if not (gboss is Dictionary) or str((gboss as Dictionary).get("type", "")) != "big_boo_boss" \
			or int((gboss as Dictionary).get("tx", -1)) != 84 \
			or int((gboss as Dictionary).get("ty", -1)) != 22 \
			or str((gboss as Dictionary).get("archetype", "")) != "ghost":
		_fail("w5_ghost_house_2 boss config wrong/missing (big_boo_boss @ 84,22 ghost)")
	if not (ghost.get("goal_post") is Array):
		_fail("w5_ghost_house_2 missing goal_post")

	# --- Blue Switch Palace: giant blue switch + goal post ---
	var palace: Dictionary = loaded.get("w5_blue_palace", {})
	var has_giant_blue := false
	for entry in palace.get("blocks", []):
		var blk: Dictionary = entry
		if str(blk.get("type", "")) != "switch_palace":
			continue
		var meta: Variant = blk.get("meta", {})
		if meta is Dictionary and str((meta as Dictionary).get("palace_color", "")) == "blue" \
				and bool((meta as Dictionary).get("is_giant_switch", false)):
			has_giant_blue = true
	if not has_giant_blue:
		_fail("w5_blue_palace must contain a giant blue switch_palace block")
	if not (palace.get("goal_post") is Array):
		_fail("w5_blue_palace missing goal_post")

	# --- Forest Secret Area: sky biome, 5 DCs, midpoint + goal ---
	var secret_area: Dictionary = loaded.get("w5_5_forest_secret", {})
	if str(secret_area.get("biome", "")) != "sky":
		_fail("w5_5_forest_secret must be a sky-biome bonus route")
	if (secret_area.get("dragon_coins", []) as Array).size() != 5:
		_fail("w5_5_forest_secret should carry exactly 5 dragon coins")
	if not (secret_area.get("midpoint") is Array):
		_fail("w5_5_forest_secret missing midpoint")
	if not (secret_area.get("goal_post") is Array):
		_fail("w5_5_forest_secret missing goal_post")

	# --- Roy Castle: koopaling_a climber boss + midpoint ---
	var castle: Dictionary = loaded.get("w5_castle_5", {})
	var cboss: Variant = castle.get("boss")
	if not (cboss is Dictionary) or str((cboss as Dictionary).get("type", "")) != "koopaling_a" \
			or int((cboss as Dictionary).get("tx", -1)) != 88 \
			or int((cboss as Dictionary).get("ty", -1)) != 26 \
			or str((cboss as Dictionary).get("archetype", "")) != "climber":
		_fail("w5_castle_5 boss config wrong/missing (koopaling_a @ 88,26 climber)")
	if not (castle.get("midpoint") is Array):
		_fail("w5_castle_5 missing midpoint")

	# --- overworld graph: the Forest of Illusion loop + W5 -> W6 handoff ---
	var node_edges: Dictionary = {}
	for row in world5:
		node_edges[str((row as Dictionary).get("overworld_node", ""))] \
			= (row as Dictionary).get("edges", [])

	# Normal-exit cycle: ow_w5_1 -> ow_w5_2 -> ow_w5_3 -> ow_w5_4 -> ow_w5_1.
	var loop := ["ow_w5_1", "ow_w5_2", "ow_w5_3", "ow_w5_4", "ow_w5_1"]
	for i in range(loop.size() - 1):
		var edges_raw: Variant = node_edges.get(loop[i], [])
		if not (edges_raw is Array) or not (edges_raw as Array).has(loop[i + 1]):
			_fail("Forest of Illusion loop edge missing: %s -> %s" % [loop[i], loop[i + 1]])

	# Secret-exit breakouts exist on the overworld graph.
	for breakout in ["ow_w5_ghost_house", "ow_w5_blue_palace", "ow_w5_secret"]:
		var found := false
		for key in node_edges:
			var edges_raw: Variant = node_edges[key]
			if edges_raw is Array and (edges_raw as Array).has(breakout):
				found = true
		if not found:
			_fail("no overworld edge reaches secret node " + breakout)

	# Roy Castle connects onward to World 6.
	var castle_edges_raw: Variant = node_edges.get("ow_w5_castle", [])
	if not (castle_edges_raw is Array) or not (castle_edges_raw as Array).has("ow_w6_1"):
		_fail("ow_w5_castle must connect to ow_w6_1")

	# Full reachability from ow_w4_1's successor through the castle to W6.
	var frontier: Array[String] = ["ow_w5_1"]
	var seen: Dictionary = {"ow_w5_1": true}
	var reached_castle := false
	while not frontier.is_empty():
		var node: String = frontier.pop_back()
		if node == "ow_w5_castle":
			reached_castle = true
		var edges_raw2: Variant = node_edges.get(node, [])
		if not (edges_raw2 is Array):
			continue
		for edge in (edges_raw2 as Array):
			var next_node := str(edge)
			if not seen.has(next_node):
				seen[next_node] = true
				frontier.append(next_node)
	if not reached_castle:
		_fail("ow_w5_1 must reach ow_w5_castle through the Forest of Illusion graph")

	# W4 castle -> W5 handoff (Ludwig Castle edge into ow_w5_1).
	var world4: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(4)
	var w4_to_w5 := false
	for row in world4:
		if str((row as Dictionary).get("stage_id", "")) == "w4_castle_4" \
				and ((row as Dictionary).get("edges", []) as Array).has("ow_w5_1"):
			w4_to_w5 = true
	if not w4_to_w5:
		_fail("W4 castle must connect to ow_w5_1")

	_finish()

func _finish() -> void:
	if _ok:
		print("PASS: M63")
	quit(0 if _ok else 1)