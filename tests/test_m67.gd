extends SceneTree

## M67 — Special World campaign content test: all eight expert stages
## (Gnarly .. Funky) validate and instantiate cleanly as world 9 'special'
## biome StageData with 4-beat intent briefs and 5 Dragon Coins each, the
## manifest registers SPECIAL_WORLD_STAGES under WORLD_REGISTRY[9] chaining
## ow_special_1..8 (Funky loops back to ow_w1_1), and WorldState grants the
## Autumn Overworld palette reward only after ALL eight stages are cleared —
## persisted across serialize()/deserialize().

const LOADER_PATH := "res://scripts/world/stage_loader.gd"
const MANIFEST_SCRIPT: GDScript = preload("res://scripts/campaign/campaign_manifest.gd")
const WORLD_STATE_PATH := "res://autoload/world_state.gd"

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
	print("FAIL: M67 — ", message)
	_ok = false

# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var loader_script: GDScript = load(LOADER_PATH) as GDScript
	if loader_script == null:
		_fail("could not load stage_loader.gd")
		_finish()
		return

	# --- manifest registry sanity: world 9 is the eight Special World stages ---
	var special_stages: Array[Dictionary] = MANIFEST_SCRIPT.get_world_stages(9)
	if special_stages.size() != 8:
		_fail("world 9 should register exactly 8 Special World stages, got %d" % special_stages.size())
	var paths: Array[String] = []
	for row in special_stages:
		paths.append(str((row as Dictionary).get("file", "")))

	# --- every Special World stage JSON loads + validates ---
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

	var expected_ids: Array[String] = [
		"special_1_gnarly", "special_2_tubular", "special_3_way_cool",
		"special_4_awesome", "special_5_groovy", "special_6_mondo",
		"special_7_outrageous", "special_8_funky",
	]
	for id in expected_ids:
		if not loaded.has(id):
			_fail("missing Special World stage: %s" % id)
	if loaded.size() != 8:
		_fail("expected 8 valid Special World stage dicts, got %d" % loaded.size())

	# --- metadata + intent brief richness for all eight stages ---
	var expected_names: Dictionary = {
		"special_1_gnarly": "Gnarly",
		"special_2_tubular": "Tubular",
		"special_3_way_cool": "Way Cool",
		"special_4_awesome": "Awesome",
		"special_5_groovy": "Groovy",
		"special_6_mondo": "Mondo",
		"special_7_outrageous": "Outrageous",
		"special_8_funky": "Funky",
	}
	for id in expected_names:
		var data: Dictionary = loaded.get(id, {})
		if data.is_empty():
			continue
		if int(data.get("world", -1)) != 9:
			_fail("%s must live in world 9" % id)
		if str(data.get("biome", "")) != "special":
			_fail("%s must use the 'special' biome" % id)
		if str(data.get("display_name", "")) != str(expected_names[id]):
			_fail("%s display_name mismatch (expected %s)" % [id, str(expected_names[id])])
		var brief: Variant = data.get("intent_brief", {})
		if not (brief is Dictionary) or (brief as Dictionary).is_empty():
			_fail("%s missing intent_brief" % id)
			continue
		var b: Dictionary = brief
		if str(b.get("mechanic_to_teach", "")).is_empty() \
				or str(b.get("signature_set_piece", "")).is_empty() \
				or str(b.get("callback", "")).is_empty() \
				or (b.get("beat_sheet", []) as Array).size() != 4:
			_fail("%s intent_brief must carry a full 4-beat beat sheet" % id)

	# --- every stage: exactly 5 dragon coins, midpoint AND goal post ---
	for id in expected_ids:
		var data: Dictionary = loaded.get(id, {})
		if data.is_empty():
			continue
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

	# --- overworld graph: ow_special_1..7 chain, Funky loops to Yoshi's Island ---
	var node_edges: Dictionary = {}
	for row in special_stages:
		node_edges[str((row as Dictionary).get("overworld_node", ""))] \
			= (row as Dictionary).get("edges", [])
	for i in range(1, 8):
		var node := "ow_special_%d" % i
		var edges_raw: Variant = node_edges.get(node, [])
		if not (edges_raw is Array) or not (edges_raw as Array).has("ow_special_%d" % (i + 1)):
			_fail("special world edge missing: %s -> ow_special_%d" % [node, i + 1])
	var funky_edges: Variant = node_edges.get("ow_special_8", [])
	if not (funky_edges is Array) or not (funky_edges as Array).has("ow_w1_1"):
		_fail("ow_special_8 must edge back to ow_w1_1 (Yoshi's Island)")

	# --- WorldState: Autumn Overworld palette reward flow ---
	var ws := root.get_node_or_null("WorldState")
	if ws == null:
		ws = load(WORLD_STATE_PATH).new()
		ws.name = "WorldState"
		root.add_child(ws)
	ws.reset_state()

	var signal_hits: Array[bool] = []
	var on_autumn := func(unlocked: bool) -> void:
		signal_hits.append(unlocked)
	ws.autumn_palette_changed.connect(on_autumn)

	if ws.autumn_palette_unlocked:
		_fail("autumn_palette_unlocked should start false after reset_state()")

	# Clearing 7 of 8 stages must NOT unlock the palette.
	for i in range(7):
		var stage_id := str(expected_ids[i])
		if not bool(ws.unlock_exit(stage_id, "normal")):
			_fail("unlock_exit failed for %s" % stage_id)
		if ws.is_exit_unlocked(stage_id, "secret"):
			_fail("%s should not have a secret exit yet" % stage_id)
	if ws.autumn_palette_unlocked:
		_fail("autumn_palette_unlocked must stay false with only 7/8 cleared")
	if signal_hits.is_empty():
		pass
	else:
		_fail("autumn_palette_changed fired early at 7/8 stages")

	# The 8th clear (Funky) unlocks the palette and emits exactly once.
	if not bool(ws.unlock_exit(str(expected_ids[7]), "normal")):
		_fail("unlock_exit failed for special_8_funky")
	if not ws.autumn_palette_unlocked:
		_fail("autumn_palette_unlocked must flip true after clearing all 8 stages")
	if signal_hits.size() != 1 or not bool(signal_hits[0]):
		_fail("autumn_palette_changed(true) must fire exactly once on full clear")
	if not bool(ws.check_autumn_palette_unlock()):
		_fail("check_autumn_palette_unlock() should return true when complete")

	# --- persistence: serialize/deserialize round-trip keeps the reward ---
	var save: Dictionary = ws.to_save_dict()
	ws.reset_state()
	if ws.autumn_palette_unlocked:
		_fail("reset_state must clear autumn_palette_unlocked")
	if not bool(ws.from_save_dict(save)):
		_fail("from_save_dict failed to restore save")
	elif not ws.autumn_palette_unlocked:
		_fail("autumn_palette_unlocked lost across serialize/deserialize")

	ws.reset_state()

	_finish()

func _finish() -> void:
	if _ok:
		print("PASS: M67")
	quit(0 if _ok else 1)