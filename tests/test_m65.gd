extends SceneTree

## M65 — World 7 campaign content test (Valley of Bowser): all eight
## StageData JSONs validate and instantiate cleanly, carry rich 4-beat
## intent briefs with 5-dragon-coin normal stages, wire both Final Castle
## doors (Front Door via Larry Castle, Back Door via Valley Fortress /
## Valley 4's secret exit), stage Larry's tilter duel, Reznor's wheel and
## the Clown Car finale — completing the campaign graph.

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
	print("FAIL: M65 — ", message)
	_ok = false

# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var loader_script: GDScript = load(LOADER_PATH) as GDScript
	if loader_script == null:
		_fail("could not load stage_loader.gd")
		_finish()
		return

	# --- manifest registry sanity ---
	var world7: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(7)
	if world7.size() != 8:
		_fail("world 7 should register exactly 8 stages, got %d" % world7.size())
	var paths: Array[String] = []
	for row in world7:
		paths.append(str((row as Dictionary).get("file", "")))

	# --- every World 7 stage JSON loads + validates ---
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
		_fail("expected 8 valid World 7 stage dicts, got %d" % loaded.size())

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
	for id in ["w7_1_valley_1", "w7_2_valley_2", "w7_3_valley_3", "w7_4_valley_4"]:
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

	# --- Valley 1: cavern maze with Chargin' Chucks + Buzzy Beetles ---
	var valley1: Dictionary = loaded.get("w7_1_valley_1", {})
	if str(valley1.get("biome", "")) != "cavern":
		_fail("w7_1 must be a cavern-biome stage")
	var has_chuck := false
	var has_buzzy := false
	for entry in valley1.get("enemies", []):
		var e: Dictionary = entry
		if str(e.get("type", "")) == "chargin_chuck":
			has_chuck = true
		if str(e.get("variant", "")) == "buzzy":
			has_buzzy = true
	if not has_chuck or not has_buzzy:
		_fail("w7_1 must garrison Chargin' Chucks and Buzzy Beetles")

	# --- secret exits: w7_2 -> fortress, w7_4 -> final castle, ghost -> larry ---
	var se_checks := {
		"w7_2_valley_2": "w7_fortress_3",
		"w7_4_valley_4": "w7_final_castle",
		"w7_ghost_house_3": "w7_5_larry_castle",
	}
	for id in se_checks:
		var data: Dictionary = loaded.get(id, {})
		var se: Variant = data.get("secret_exit")
		if not (se is Dictionary):
			_fail("%s missing secret_exit" % id)
			continue
		var se_dict: Dictionary = se
		if str(se_dict.get("target_area", "")) != str(se_checks[id]):
			_fail("%s secret_exit must target %s" % [id, str(se_checks[id])])
		elif int(se_dict.get("keyhole_tx", -1)) < 0 \
				or str(se_dict.get("key_tx", "")).is_empty():
			_fail("%s secret_exit must use a hidden key + keyhole pair" % id)

	# --- Shifting Cavern: Swoopers overhead ---
	var valley2: Dictionary = loaded.get("w7_2_valley_2", {})
	var has_swooper := false
	for entry in valley2.get("enemies", []):
		if str((entry as Dictionary).get("type", "")) == "swooper":
			has_swooper = true
	if not has_swooper:
		_fail("w7_2 must dive-bomb Swoopers from the ceiling")

	# --- Valley Chasm: Bullet/Banzai Bills + Spiny ledges ---
	var valley3: Dictionary = loaded.get("w7_3_valley_3", {})
	var has_bullet := false
	var has_banzai := false
	var has_spiny := false
	for entry in valley3.get("enemies", []):
		var e: Dictionary = entry
		if str(e.get("type", "")) == "bullet_bill":
			if str(e.get("variant", "")) == "bullet":
				has_bullet = true
			elif str(e.get("variant", "")) == "banzai":
				has_banzai = true
		if str(e.get("type", "")) == "spiny" and str(e.get("variant", "")) != "buzzy":
			has_spiny = true
	if not has_bullet or not has_banzai or not has_spiny:
		_fail("w7_3 must mix Bullet/Banzai Bills with Spiny ledges")

	# --- Lava Vault: piranha plants on the lava steps ---
	var valley4: Dictionary = loaded.get("w7_4_valley_4", {})
	var has_piranha := false
	for entry in valley4.get("enemies", []):
		if str((entry as Dictionary).get("type", "")) == "piranha_plant":
			has_piranha = true
	if not has_piranha:
		_fail("w7_4 must erupt Piranha Plants from the vault pipes")

	# --- Ghost House: Boo rings + Eeries + goal post ---
	var ghost: Dictionary = loaded.get("w7_ghost_house_3", {})
	if str(ghost.get("biome", "")) != "ghost":
		_fail("w7_ghost_house_3 must be a ghost-biome stage")
	var has_boo_ring := false
	var has_eerie := false
	for entry in ghost.get("enemies", []):
		match str((entry as Dictionary).get("variant", "")):
			"boo_ring":
				has_boo_ring = true
			"eerie":
				has_eerie = true
	if not has_boo_ring or not has_eerie:
		_fail("ghost house must field Boo rings and Eeries")
	if not (ghost.get("goal_post") is Array):
		_fail("w7_ghost_house_3 missing goal_post")

	# --- Larry Castle: castle hazards + tilter koopaling_a boss ---
	var larry: Dictionary = loaded.get("w7_5_larry_castle", {})
	if str(larry.get("biome", "")) != "castle":
		_fail("w7_5 must be a castle-biome stage")
	var has_thwomp := false
	var has_dry_bones := false
	for entry in larry.get("enemies", []):
		match str((entry as Dictionary).get("variant", "")):
			"thwomp":
				has_thwomp = true
			"dry_bones":
				has_dry_bones = true
	if not has_thwomp or not has_dry_bones:
		_fail("Larry Castle must mix Thwomps and Dry Bones")
	var lboss: Variant = larry.get("boss")
	if not (lboss is Dictionary) or str((lboss as Dictionary).get("type", "")) != "koopaling_a" \
			or int((lboss as Dictionary).get("tx", -1)) != 88 \
			or int((lboss as Dictionary).get("ty", -1)) != 26 \
			or str((lboss as Dictionary).get("archetype", "")) != "tilter":
		_fail("Larry Castle boss config wrong/missing (koopaling_a @ 88,26 tilter)")
	if not (larry.get("midpoint") is Array):
		_fail("Larry Castle missing midpoint")

	# --- Valley Fortress: gauntlet + Reznor wheel boss ---
	var fortress: Dictionary = loaded.get("w7_fortress_3", {})
	var f_thwomp := false
	var f_dry_bones := false
	var f_bony := false
	for entry in fortress.get("enemies", []):
		match str((entry as Dictionary).get("variant", "")):
			"thwomp":
				f_thwomp = true
			"dry_bones":
				f_dry_bones = true
			"bony_beetle":
				f_bony = true
	if not f_thwomp or not f_dry_bones or not f_bony:
		_fail("Valley Fortress must mix Thwomps, Dry Bones and Bony Beetles")
	var fboss: Variant = fortress.get("boss")
	if not (fboss is Dictionary) or str((fboss as Dictionary).get("type", "")) != "reznor" \
			or int((fboss as Dictionary).get("tx", -1)) != 86 \
			or int((fboss as Dictionary).get("ty", -1)) != 22 \
			or str((fboss as Dictionary).get("archetype", "")) != "wheel":
		_fail("Valley Fortress boss config wrong/missing (reznor @ 86,22 wheel)")
	if not (fortress.get("midpoint") is Array):
		_fail("Valley Fortress missing midpoint")

	# --- Final Castle: both doors + Clown Car finale ---
	var castle: Dictionary = loaded.get("w7_final_castle", {})
	if str(castle.get("biome", "")) != "castle":
		_fail("w7_final_castle must be a castle-biome stage")
	var spawns: Variant = castle.get("spawns")
	if not (spawns is Dictionary) or not (spawns as Dictionary).has("default") \
			or not (spawns as Dictionary).has("back_door"):
		_fail("Final Castle must declare BOTH 'default' and 'back_door' spawns")
	var cboss: Variant = castle.get("boss")
	if not (cboss is Dictionary) or str((cboss as Dictionary).get("type", "")) != "clown_car_boss" \
			or int((cboss as Dictionary).get("tx", -1)) != 96 \
			or int((cboss as Dictionary).get("ty", -1)) != 22 \
			or str((cboss as Dictionary).get("archetype", "")) != "finale":
		_fail("Final Castle boss config wrong/missing (clown_car_boss @ 96,22 finale)")
	if not (castle.get("midpoint") is Array):
		_fail("Final Castle missing midpoint")

	# --- overworld graph: W6 handoff + both Final Castle doors ---
	var node_edges: Dictionary = {}
	for row in world7:
		node_edges[str((row as Dictionary).get("overworld_node", ""))] \
			= (row as Dictionary).get("edges", [])

	var required_edges := {
		"ow_w7_1": ["ow_w7_ghost", "ow_w7_2"],
		"ow_w7_ghost": ["ow_w7_fortress"],
		"ow_w7_2": ["ow_w7_3", "ow_w7_fortress"],
		"ow_w7_3": ["ow_w7_4"],
		"ow_w7_fortress": ["ow_w7_4"],
		"ow_w7_4": ["ow_w7_larry", "ow_w7_final_castle"],
		"ow_w7_larry": ["ow_w7_final_castle"],
	}
	for node in required_edges:
		var targets: Array = required_edges[node]
		var edges_raw: Variant = node_edges.get(node, [])
		if not (edges_raw is Array):
			_fail("overworld node %s has no edge list" % node)
			continue
		for target in targets:
			if not (edges_raw as Array).has(str(target)):
				_fail("overworld edge missing: %s -> %s" % [node, str(target)])

	# W6 hands the campaign off into World 7.
	var world6: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(6)
	var w6_to_w7 := false
	for row in world6:
		if str((row as Dictionary).get("overworld_node", "")) == "ow_w6_castle" \
				and ((row as Dictionary).get("edges", []) as Array).has("ow_w7_1"):
			w6_to_w7 = true
	if not w6_to_w7:
		_fail("ow_w6_castle must connect to ow_w7_1")

	# Full reachability from World 7's door into the Final Castle.
	var frontier: Array[String] = ["ow_w7_1"]
	var seen: Dictionary = {"ow_w7_1": true}
	var reached_larry := false
	var reached_final := false
	while not frontier.is_empty():
		var node: String = frontier.pop_back()
		if node == "ow_w7_larry":
			reached_larry = true
		if node == "ow_w7_final_castle":
			reached_final = true
		var edges_raw2: Variant = node_edges.get(node, [])
		if not (edges_raw2 is Array):
			continue
		for edge in (edges_raw2 as Array):
			var next_node := str(edge)
			if not seen.has(next_node):
				seen[next_node] = true
				frontier.append(next_node)
	if not reached_larry or not reached_final:
		_fail("W7 graph must reach ow_w7_larry and the Final Castle")

	_finish()

func _finish() -> void:
	if _ok:
		print("PASS: M65")
	quit(0 if _ok else 1)