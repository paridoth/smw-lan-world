extends SceneTree

## M64 — World 6 campaign content test (Chocolate Island): all seven
## StageData JSONs validate and instantiate cleanly, carry rich 4-beat
## intent briefs and 5-dragon-coin normal stages, wire the w6_2 secret
## exit into the Chocolate Secret shortcut, stage Reznor in the fortress
## and Wendy's pipe_decoy duel — and hand the campaign off to World 7.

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
	print("FAIL: M64 — ", message)
	_ok = false

# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var loader_script: GDScript = load(LOADER_PATH) as GDScript
	if loader_script == null:
		_fail("could not load stage_loader.gd")
		_finish()
		return

	# --- manifest registry sanity ---
	var world6: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(6)
	if world6.size() != 7:
		_fail("world 6 should register exactly 7 stages, got %d" % world6.size())
	var paths: Array[String] = []
	for row in world6:
		paths.append(str((row as Dictionary).get("file", "")))

	# --- every World 6 stage JSON loads + validates ---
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
		_fail("expected 7 valid World 6 stage dicts, got %d" % loaded.size())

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

	# --- dynamic stages: 5 dragon coins, midpoint, goal post ---
	for id in ["w6_1_choco_island_1", "w6_2_choco_dynamic", "w6_3_choco_canyon", "w6_4_choco_cavern", "w6_5_choco_secret"]:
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

	# --- w6_2 secret exit -> Chocolate Secret bonus shortcut ---
	var dynamic: Dictionary = loaded.get("w6_2_choco_dynamic", {})
	var se: Variant = dynamic.get("secret_exit")
	if not (se is Dictionary) \
			or str((se as Dictionary).get("target_area", "")) != "w6_5_choco_secret":
		_fail("w6_2_choco_dynamic secret_exit must target w6_5_choco_secret")
	else:
		var se_dict: Dictionary = se
		if str(se_dict.get("key_tx", "")).is_empty() or int(se_dict.get("keyhole_tx", -1)) < 0:
			_fail("w6_2 secret_exit must use a hidden key + keyhole pair")

	# --- Chocolate Crags 1: steep slopes + Rexes + Chargin' Chucks ---
	var crags: Dictionary = loaded.get("w6_1_choco_island_1", {})
	if (crags.get("slopes", []) as Array).is_empty():
		_fail("w6_1 must use Chocolate Island's steep slopes")
	var has_rex := false
	var has_chuck := false
	for entry in crags.get("enemies", []):
		match str((entry as Dictionary).get("type", "")):
			"rex":
				has_rex = true
			"chargin_chuck":
				has_chuck = true
	if not has_rex or not has_chuck:
		_fail("w6_1 must garrison Rexes and Chargin' Chucks")

	# --- Cocoa Canyon: sky biome, Banzai/Bullet Bills + Paratroopas ---
	var canyon: Dictionary = loaded.get("w6_3_choco_canyon", {})
	if str(canyon.get("biome", "")) != "sky":
		_fail("w6_3 must be a sky-biome canyon")
	var has_banzai := false
	var has_paratroopa := false
	for entry in canyon.get("enemies", []):
		var e: Dictionary = entry
		if str(e.get("type", "")) == "bullet_bill" and str(e.get("variant", "")) == "banzai":
			has_banzai = true
		if str(e.get("type", "")) == "koopa" and str(e.get("variant", "")) == "paratroopa":
			has_paratroopa = true
	if not has_banzai or not has_paratroopa:
		_fail("w6_3 must mix Banzai Bills and Koopa Paratroopas")

	# --- Fudge Depths: Spiny/Buzzy Beetles + ON/OFF dotted bridge blocks ---
	var depths: Dictionary = loaded.get("w6_4_choco_cavern", {})
	if str(depths.get("biome", "")) != "cavern":
		_fail("w6_4 must be a cavern-biome stage")
	var has_buzzy := false
	var has_on_off_bridge := false
	for entry in depths.get("blocks", []):
		if str((entry as Dictionary).get("type", "")) == "on_off":
			has_on_off_bridge = true
	for entry in depths.get("enemies", []):
		if str((entry as Dictionary).get("variant", "")) == "buzzy":
			has_buzzy = true
	if not has_buzzy or not has_on_off_bridge:
		_fail("w6_4 must field Buzzy Beetles and ON/OFF bridge blocks")

	# --- Chocolate Secret: bonus shortcut cavern, sky-free rewards ---
	var secret: Dictionary = loaded.get("w6_5_choco_secret", {})
	if str(secret.get("biome", "")) != "cavern":
		_fail("w6_5 must be a cavern-biome bonus shortcut")

	# --- Chocolate Fortress: Thwomp/Dry Bones + Reznor wheel boss ---
	var fortress: Dictionary = loaded.get("w6_fortress_2", {})
	var has_thwomp := false
	var has_dry_bones := false
	for entry in fortress.get("enemies", []):
		match str((entry as Dictionary).get("variant", "")):
			"thwomp":
				has_thwomp = true
			"dry_bones":
				has_dry_bones = true
	if not has_thwomp or not has_dry_bones:
		_fail("w6_fortress must mix Thwomps and Dry Bones")
	var fboss: Variant = fortress.get("boss")
	if not (fboss is Dictionary) or str((fboss as Dictionary).get("type", "")) != "reznor" \
			or int((fboss as Dictionary).get("tx", -1)) != 86 \
			or int((fboss as Dictionary).get("ty", -1)) != 22 \
			or str((fboss as Dictionary).get("archetype", "")) != "wheel":
		_fail("w6_fortress boss config wrong/missing (reznor @ 86,22 wheel)")
	if not (fortress.get("midpoint") is Array):
		_fail("w6_fortress missing midpoint")

	# --- Wendy Castle: castle hazards + pipe_decoy koopaling_b boss ---
	var castle: Dictionary = loaded.get("w6_castle_6", {})
	if str(castle.get("biome", "")) != "castle":
		_fail("w6_castle_6 must be a castle-biome stage")
	var cboss: Variant = castle.get("boss")
	if not (cboss is Dictionary) or str((cboss as Dictionary).get("type", "")) != "koopaling_b" \
			or int((cboss as Dictionary).get("tx", -1)) != 88 \
			or int((cboss as Dictionary).get("ty", -1)) != 26 \
			or str((cboss as Dictionary).get("archetype", "")) != "pipe_decoy":
		_fail("w6_castle_6 boss config wrong/missing (koopaling_b @ 88,26 pipe_decoy)")
	if not (castle.get("midpoint") is Array):
		_fail("w6_castle_6 missing midpoint")

	# --- overworld graph: ow_w5_castle -> W6 chain -> ow_w7_1 ---
	var node_edges: Dictionary = {}
	for row in world6:
		node_edges[str((row as Dictionary).get("overworld_node", ""))] \
			= (row as Dictionary).get("edges", [])

	# Main route + secret shortcut edges.
	var required_edges := {
		"ow_w6_1": ["ow_w6_2"],
		"ow_w6_2": ["ow_w6_3", "ow_w6_5"],
		"ow_w6_3": ["ow_w6_4"],
		"ow_w6_4": ["ow_w6_fortress"],
		"ow_w6_fortress": ["ow_w6_castle"],
		"ow_w6_5": ["ow_w6_castle"],
		"ow_w6_castle": ["ow_w7_1"],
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

	# W5 castle hands off into World 6.
	var world5: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(5)
	var w5_to_w6 := false
	for row in world5:
		if str((row as Dictionary).get("overworld_node", "")) == "ow_w5_castle" \
				and ((row as Dictionary).get("edges", []) as Array).has("ow_w6_1"):
			w5_to_w6 = true
	if not w5_to_w6:
		_fail("ow_w5_castle must connect to ow_w6_1")

	# Full reachability: ow_w6_1 reaches Wendy Castle then World 7.
	var frontier: Array[String] = ["ow_w6_1"]
	var seen: Dictionary = {"ow_w6_1": true}
	var reached_castle := false
	var reached_w7 := false
	while not frontier.is_empty():
		var node: String = frontier.pop_back()
		if node == "ow_w6_castle":
			reached_castle = true
		if node == "ow_w7_1":
			reached_w7 = true
		var edges_raw2: Variant = node_edges.get(node, [])
		if not (edges_raw2 is Array):
			continue
		for edge in (edges_raw2 as Array):
			var next_node := str(edge)
			if not seen.has(next_node):
				seen[next_node] = true
				frontier.append(next_node)
	if not reached_castle or not reached_w7:
		_fail("W6 graph must reach ow_w6_castle and onward to ow_w7_1")

	_finish()

func _finish() -> void:
	if _ok:
		print("PASS: M64")
	quit(0 if _ok else 1)