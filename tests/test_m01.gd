extends SceneTree

func _initialize() -> void:
	var input_config = load("res://autoload/input_config.gd").new()
	var area_registry = load("res://autoload/area_registry.gd").new()
	root.add_child(input_config)
	root.add_child(area_registry)
	input_config.ensure_actions()

	var ok: bool = true

	for area_id in ["hub_meadow", "sunlit_plains", "crystal_cavern", "sky_bridges"]:
		if not area_registry.has_area(area_id):
			print("FAIL: missing area ", area_id)
			ok = false
	if area_registry.get_all_area_ids().size() != 4:
		print("FAIL: expected 4 areas")
		ok = false

	var expected_offsets: Array[Vector2] = [
		Vector2(0, 0), Vector2(32768.0, 0), Vector2(65536.0, 0), Vector2(98304.0, 0)
	]
	for i in range(expected_offsets.size()):
		if area_registry.get_world_offset(area_registry.get_all_area_ids()[i]) != expected_offsets[i]:
			print("FAIL: offset spacing mismatch for slot ", i)
			ok = false

	for area_id in area_registry.get_all_area_ids():
		var bounds: Rect2 = area_registry.get_world_bounds(area_id)
		if bounds.position != area_registry.get_world_offset(area_id):
			print("FAIL: bounds position mismatch: ", area_id)
			ok = false
		var spawn: Vector2 = area_registry.get_world_spawn(area_id, "default")
		if not bounds.has_point(spawn):
			print("FAIL: spawn point out of bounds: ", area_id)
			ok = false
		if area_registry.get_area_at_world_pos(spawn) != area_id:
			print("FAIL: spawn point area mismatch: ", area_id)
			ok = false

	if not InputMap.has_action("jump"):
		print("FAIL: missing action jump")
		ok = false
	if not InputMap.has_action("spin_jump"):
		print("FAIL: missing action spin_jump")
		ok = false

	input_config.free()
	area_registry.free()

	if ok:
		print("PASS: M01")
		quit(0)
	else:
		print("FAIL: M01 assertions failed")
		quit(1)