extends SceneTree

## M66 — Star Road campaign content test: all five Star World StageData
## JSONs validate and instantiate cleanly, carry rich 4-beat intent briefs
## with 5-dragon-coin secret stages wiring BOTH a goal post AND a key/
## keyhole secret exit into the NEXT star road warp (star_road_5's unlocks
## the Special World), plus STAR_ROAD_SHORTCUTS linking every Star Road
## node bidirectionally to Worlds 2, 3, 4, 5 and the Final Castle.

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
	print("FAIL: M66 — ", message)
	_ok = false

# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var loader_script: GDScript = load(LOADER_PATH) as GDScript
	if loader_script == null:
		_fail("could not load stage_loader.gd")
		_finish()
		return

	# --- manifest registry sanity: world 8 is the five Star Road stages ---
	var star_road: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(8)
	if star_road.size() != 5:
		_fail("world 8 should register exactly 5 Star Road stages, got %d" % star_road.size())
	var paths: Array[String] = []
	for row in star_road:
		paths.append(str((row as Dictionary).get("file", "")))

	# --- every Star Road stage JSON loads + validates ---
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

	if loaded.size() != 5:
		_fail("expected 5 valid Star Road stage dicts, got %d" % loaded.size())

	# --- metadata + intent brief richness for all five stages ---
	for i in range(1, 6):
		var id := "star_road_%d" % i
		var data: Dictionary = loaded.get(id, {})
		if data.is_empty():
			continue
		if int(data.get("world", -1)) != 8:
			_fail("%s must live in world 8" % id)
		if str(data.get("display_name", "")) != "Star World %d" % i:
			_fail("%s display_name mismatch" % id)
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

	# --- every stage: 5 dragon coins, midpoint, goal post AND secret exit ---
	for id in ["star_road_1", "star_road_2", "star_road_3", "star_road_4", "star_road_5"]:
		var data: Dictionary = loaded.get(id, {})
		if (data.get("dragon_coins", []) as Array).size() != 5:
			_fail("%s should have exactly 5 dragon coins" % id)
		if not (data.get("midpoint") is Array):
			_fail("%s missing midpoint" % id)
		if not (data.get("goal_post") is Array):
			_fail("%s missing goal_post" % id)
		var se: Variant = data.get("secret_exit")
		if not (se is Dictionary):
			_fail("%s missing secret_exit" % id)
			continue
		var se_dict: Dictionary = se
		if int(se_dict.get("keyhole_tx", -1)) < 0 or str(se_dict.get("key_tx", "")).is_empty():
			_fail("%s secret_exit must use a hidden key + keyhole pair" % id)

	# --- chained secret exits: each Star World unlocks the NEXT warp ---
	var se_chain := {
		"star_road_1": "star_road_2",
		"star_road_2": "star_road_3",
		"star_road_3": "star_road_4",
		"star_road_4": "star_road_5",
		"star_road_5": "special_1_gnarly",
	}
	for id in se_chain:
		var data: Dictionary = loaded.get(id, {})
		var se: Variant = data.get("secret_exit")
		if not (se is Dictionary):
			continue
		if str((se as Dictionary).get("target_area", "")) != str(se_chain[id]):
			_fail("%s secret_exit must target %s" % [id, str(se_chain[id])])

	# --- biome assignments (star_road_2 is the underwater speedway) ---
	var biome_checks := {
		"star_road_1": "star", "star_road_2": "water", "star_road_3": "star",
		"star_road_4": "star", "star_road_5": "star",
	}
	for id in biome_checks:
		var data: Dictionary = loaded.get(id, {})
		if str(data.get("biome", "")) != str(biome_checks[id]):
			_fail("%s must use the '%s' biome" % [id, str(biome_checks[id])])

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

	# --- signature set pieces per stage (turn blocks / Cheeps / Lakitu / palace) ---
	var sr1: Dictionary = loaded.get("star_road_1", {})
	var has_turn_block := false
	for entry in sr1.get("blocks", []):
		if str((entry as Dictionary).get("type", "")) == "turn":
			has_turn_block = true
	if not has_turn_block:
		_fail("star_road_1 must be built on a Turn Block sky shaft")

	var sr2: Dictionary = loaded.get("star_road_2", {})
	var has_cheep := false
	for entry in sr2.get("enemies", []):
		if str((entry as Dictionary).get("type", "")) == "water" \
				and str((entry as Dictionary).get("variant", "")) == "cheep":
			has_cheep = true
	if not has_cheep:
		_fail("star_road_2 must swarm Cheep Cheeps")

	var sr3: Dictionary = loaded.get("star_road_3", {})
	var lakitu_count := 0
	for entry in sr3.get("enemies", []):
		if str((entry as Dictionary).get("type", "")) == "lakitu":
			lakitu_count += 1
	if lakitu_count < 2:
		_fail("star_road_3 needs multiple Lakitus for cloud-stealing")

	var sr4: Dictionary = loaded.get("star_road_4", {})
	var palace_blocks := 0
	for entry in sr4.get("blocks", []):
		if str((entry as Dictionary).get("type", "")) == "switch_palace":
			palace_blocks += 1
	var has_paratroopa := false
	for entry in sr4.get("enemies", []):
		if str((entry as Dictionary).get("variant", "")) == "paratroopa":
			has_paratroopa = true
	if palace_blocks < 2 or not has_paratroopa:
		_fail("star_road_4 needs Red/Blue switch_palace blocks + Paratroopas")

	var sr5: Dictionary = loaded.get("star_road_5", {})
	var sr5_turn := false
	for entry in sr5.get("blocks", []):
		if str((entry as Dictionary).get("type", "")) == "turn":
			sr5_turn = true
	if not sr5_turn:
		_fail("star_road_5 must sprint across Turn Blocks with the cape")

	# --- STAR_ROAD_SHORTCUTS: five bidirectional world shortcuts + special gate ---
	var expected := {
		"ow_star_1": "ow_w2_secret",
		"ow_star_2": "ow_w3_5",
		"ow_star_3": "ow_w4_5",
		"ow_star_4": "ow_w5_5",
		"ow_star_5": "ow_w7_final_castle",
	}
	for row in MANIFEST_SCRIPT.STAR_ROAD_SHORTCUTS:
		var sc: Dictionary = row
		var star_node := str(sc.get("star_node", ""))
		if expected.has(star_node) \
				and str(sc.get("home_node", "")) == str(expected[star_node]) \
				and bool(sc.get("bidirectional", false)):
			expected.erase(star_node)
	if not expected.is_empty():
		_fail("STAR_ROAD_SHORTCUTS missing: %s" % str(expected.keys()))

	# star_road_5 also gates the Special World door.
	var special_gate := false
	for row in MANIFEST_SCRIPT.STAR_ROAD_SHORTCUTS:
		if str((row as Dictionary).get("star_node", "")) == "ow_star_5" \
				and str((row as Dictionary).get("home_node", "")) == "ow_special_1":
			special_gate = true
	if not special_gate:
		_fail("STAR_ROAD_SHORTCUTS must gate ow_special_1 behind ow_star_5's secret")

	# --- Star Road overworld nodes chain through the campaign graph ---
	var node_edges: Dictionary = {}
	for row in star_road:
		node_edges[str((row as Dictionary).get("overworld_node", ""))] \
			= (row as Dictionary).get("edges", [])
	for i in range(1, 5):
		var node := "ow_star_%d" % i
		var edges_raw: Variant = node_edges.get(node, [])
		if not (edges_raw is Array) or not (edges_raw as Array).has("ow_star_%d" % (i + 1)):
			_fail("star road edge missing: %s -> ow_star_%d" % [node, i + 1])

	_finish()

func _finish() -> void:
	if _ok:
		print("PASS: M66")
	quit(0 if _ok else 1)