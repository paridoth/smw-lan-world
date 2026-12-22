extends SceneTree

## M56 — Data-Driven JSON StageData loader milestone test.

const TEMP_PATH := "user://test_m56_stage.json"

var _ran: bool = false
var _frames: int = 0

func _initialize() -> void:
	pass

func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2 or _ran:
		return false
	_ran = true
	_run_tests()
	return true

# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var ok: bool = true
	var loader_script: Script = load("res://scripts/world/stage_loader.gd")
	if loader_script == null:
		print("FAIL: could not load stage_loader.gd")
		_finish(false)
		return

	var data := _complete_stage_data()

	# --- validate accepts a complete StageData dict ---
	var errors: Array = loader_script.validate_stage_data(data)
	if not errors.is_empty():
		print("FAIL: valid stage rejected with errors: ", errors)
		ok = false

	# --- validate rejects missing required fields ---
	var missing_id := _complete_stage_data()
	missing_id.erase("id")
	if loader_script.validate_stage_data(missing_id).is_empty():
		print("FAIL: missing 'id' accepted")
		ok = false
	var missing_biome := _complete_stage_data()
	missing_biome["biome"] = "lava_party"
	if loader_script.validate_stage_data(missing_biome).is_empty():
		print("FAIL: unknown biome accepted")
		ok = false
	var missing_size := _complete_stage_data()
	missing_size.erase("size_tiles")
	if loader_script.validate_stage_data(missing_size).is_empty():
		print("FAIL: missing 'size_tiles' accepted")
		ok = false
	var missing_spawn := _complete_stage_data()
	missing_spawn["spawns"] = {"other": [1, 2]}
	if loader_script.validate_stage_data(missing_spawn).is_empty():
		print("FAIL: missing spawns.default accepted")
		ok = false

	# --- save/load JSON round-trip ---
	var save_err: int = loader_script.save_stage_json(TEMP_PATH, data)
	if save_err != OK:
		print("FAIL: save_stage_json returned error ", save_err)
		ok = false
	var reloaded: Dictionary = loader_script.load_stage_json(TEMP_PATH)
	if reloaded.is_empty():
		print("FAIL: load_stage_json returned empty dict")
		ok = false
	else:
		if str(reloaded.get("id", "")) != "w1_test_meadow":
			print("FAIL: round-tripped id mismatch")
			ok = false
		if (reloaded.get("solids", []) as Array).size() != 2:
			print("FAIL: round-tripped solids mismatch")
			ok = false
		if (reloaded.get("dragon_coins", []) as Array).size() != 5:
			print("FAIL: round-tripped dragon_coins mismatch")
			ok = false
		if not loader_script.validate_stage_data(reloaded).is_empty():
			print("FAIL: round-tripped stage failed validation")
			ok = false
	if loader_script.load_stage_json("user://definitely_missing_m56.json") != {}:
		print("FAIL: missing file did not return {}")
		ok = false

	# --- instantiate at an exact world_offset ---
	var offset := Vector2(32768.0, 0.0)
	var stage: Node2D = loader_script.instantiate_stage(data, offset)
	if stage == null:
		print("FAIL: instantiate_stage returned null")
		ok = false
	else:
		root.add_child(stage)
		if stage.position != offset:
			print("FAIL: stage position ", stage.position, " != ", offset)
			ok = false
		if stage.get_meta("stage_data", {}) == {}:
			print("FAIL: missing 'stage_data' meta")
			ok = false
		var counts: Dictionary = stage.get_meta("spawn_counts", {})
		if int(counts.get("dragon_coins", -1)) != 5 or int(counts.get("enemies", -1)) < 2:
			print("FAIL: spawn_counts wrong: ", counts)
			ok = false

		# Terrain, one-way ledge and slope exist as solid bodies.
		var terrain := stage.get_node_or_null("Terrain")
		if terrain == null or _count_class(terrain, "StaticBody2D") != 2:
			print("FAIL: expected 2 solid terrain bodies")
			ok = false
		var one_ways := stage.get_node_or_null("OneWays")
		if one_ways == null or _count_class(one_ways, "StaticBody2D") != 1:
			print("FAIL: missing one-way ledge body")
			ok = false
		else:
			for child in one_ways.get_children():
				if child is StaticBody2D and not (child as StaticBody2D).get_child(0).get("one_way_collision"):
					print("FAIL: ledge shape is not one-way")
					ok = false
		var slopes := stage.get_node_or_null("Slopes")
		if slopes == null or _count_class(slopes, "StaticBody2D") != 1:
			print("FAIL: missing slope body")
			ok = false

		# Warp portal with the right destination.
		var warps := stage.get_node_or_null("Warps")
		if warps == null or warps.get_child_count() != 1 \
				or str((warps.get_child(0) as Node).get("target_area")) != "cavern_grotto":
			print("FAIL: warp portal missing or misconfigured")
			ok = false

		# Question + brick blocks by name prefix.
		var blocks := stage.get_node_or_null("Blocks")
		if blocks == null \
				or blocks.get_node_or_null("question_10_24") == null \
				or blocks.get_node_or_null("brick_11_24") == null:
			print("FAIL: question/brick block missing")
			ok = false

		# Coins + exactly 5 dragon coins.
		var coins := stage.get_node_or_null("Coins")
		if coins == null or _count_class(coins, "Area2D") != 3:
			print("FAIL: coin pickups missing")
			ok = false
		var dcoins := stage.get_node_or_null("DragonCoins")
		if dcoins == null or _count_class(dcoins, "Area2D") != 5:
			print("FAIL: expected 5 dragon coins")
			ok = false

		# Midpoint tape + goal post.
		var has_mid := false
		for child in stage.get_children():
			if child.get_script() != null and "midpoint_gate" in str(child.get_script().resource_path):
				has_mid = true
		if not has_mid:
			print("FAIL: midpoint gate missing")
			ok = false
		var has_goal := false
		for child in stage.get_children():
			if child.get_script() != null and "goal_post" in str(child.get_script().resource_path):
				has_goal = true
		if not has_goal:
			print("FAIL: goal post missing")
			ok = false

		# Key + keyhole secret exit.
		var secret := stage.get_node_or_null("SecretExit")
		if secret == null or _count_class(secret, "CharacterBody2D") != 1 \
				or _count_class(secret, "Area2D") != 1:
			print("FAIL: secret exit key/keyhole missing")
			ok = false

		# Enemies (built-in CharacterBody2D check, no custom class_name).
		var enemies := stage.get_node_or_null("Enemies")
		if enemies == null or _count_class(enemies, "CharacterBody2D") < 2:
			print("FAIL: enemies missing")
			ok = false

	stage.free()

	# --- clean up the temp JSON file ---
	var dir := DirAccess.open("user://")
	if dir != null and dir.file_exists("test_m56_stage.json"):
		dir.remove("test_m56_stage.json")

	_finish(ok)

func _count_class(node: Node, class_name_hint: String) -> int:
	var count := 0
	for child in node.get_children():
		if child.is_class(class_name_hint):
			count += 1
	return count

func _finish(ok: bool) -> void:
	if ok:
		print("PASS: M56")
	else:
		print("FAILURES in M56 test run")
	quit(0 if ok else 1)

# ------------------------------------------------------------------ fixtures

func _complete_stage_data() -> Dictionary:
	return {
		"id": "w1_test_meadow",
		"display_name": "M56 Test Meadow",
		"world": 1,
		"biome": "meadow",
		"size_tiles": [120, 34],
		"spawns": {"default": [8, 29]},
		"solids": [
			[0, 30, 120, 4],
			[60, 26, 8, 4]
		],
		"one_ways": [
			[20, 25, 6]
		],
		"slopes": [
			[30, 34, 28, 30, 30]
		],
		"warps": [
			{"name": "test_warp", "tx": 5, "ty": 29, "target_area": "cavern_grotto", "target_spawn": "default", "style": "pipe", "label": "Test Pipe"}
		],
		"blocks": [
			{"type": "question", "tx": 10, "ty": 24, "meta": {}},
			{"type": "brick", "tx": 11, "ty": 24, "meta": {}}
		],
		"coins": [
			[14, 28], [15, 28], [16, 28]
		],
		"dragon_coins": [
			[30, 27], [40, 29], [70, 29], [90, 25], [100, 29]
		],
		"enemies": [
			{"type": "galoomba", "tx": 50, "ty": 29, "variant": ""},
			{"type": "koopa", "tx": 80, "ty": 29, "variant": "red"}
		],
		"midpoint": [64, 29],
		"goal_post": [110, 29],
		"secret_exit": {"key_tx": 95, "key_ty": 29, "keyhole_tx": 118, "keyhole_ty": 29, "target_area": "special_world_1"},
		"intent_brief": {"set_piece": "meadow intro beat"}
	}