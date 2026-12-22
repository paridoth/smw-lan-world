extends SceneTree

var _frame_count: int = 0
var _ok: bool = true
var _ran: bool = false
var _area_registry: Node = null

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle one frame before building/verifying.
func _process(_delta: float) -> bool:
	if _ran:
		return true
	if _frame_count < 2:
		_frame_count += 1
		return false
	_ran = true
	_run_tests()
	return true

static func _collect_by_class(node: Node, class_name_str: String) -> Array[Node]:
	var out: Array[Node] = []
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		for child in current.get_children():
			if (child as Node).is_class(class_name_str):
				out.append(child)
			stack.append(child)
	return out

func _fail(message: String) -> void:
	print("FAIL: M04 — ", message)
	_ok = false

func _run_tests() -> void:
	_area_registry = root.get_node_or_null("AreaRegistry")
	if _area_registry == null:
		_area_registry = load("res://autoload/area_registry.gd").new()
		_area_registry.name = "AreaRegistry"
		root.add_child(_area_registry)

	var builder: GDScript = load("res://scripts/world/area_builder.gd")
	var areas: Dictionary = builder.build_all_areas(root, _area_registry)

	var expected_ids: Array[String] = ["hub_meadow", "sunlit_plains", "crystal_cavern", "sky_bridges"]
	if areas.size() != 4:
		_fail("expected 4 area nodes, got %d" % areas.size())

	for area_id in expected_ids:
		var node: Node2D = areas.get(area_id) as Node2D
		if node == null:
			_fail("missing area node for " + area_id)
			continue
		if str(node.name) != "Area_" + area_id:
			_fail(area_id + ": unexpected node name " + str(node.name))
		if str(node.get_meta("area_id", "")) != area_id:
			_fail(area_id + ": missing/incorrect area_id meta")
		var expected_offset: Vector2 = _area_registry.get_world_offset(area_id)
		if node.position != expected_offset:
			_fail(area_id + ": position " + str(node.position) + " != world offset " + str(expected_offset))

		# Collision structure checks.
		var bodies: Array[Node] = _collect_by_class(node, "StaticBody2D")
		var has_solid := false
		var has_oneway := false
		for body in bodies:
			var sb := body as StaticBody2D
			if int(sb.collision_layer) == 1:
				has_solid = true
			elif int(sb.collision_layer) == 2:
				for child in sb.get_children():
					var shape_node := child as CollisionShape2D
					if shape_node != null and shape_node.one_way_collision:
						has_oneway = true
		if not has_solid:
			_fail(area_id + ": no solid StaticBody2D on layer 1")
		if not has_oneway:
			_fail(area_id + ": no one-way StaticBody2D on layer 2")

		var hazards: Array[Node] = _collect_by_class(node, "Area2D")
		var has_hazard := false
		for hazard in hazards:
			var area2d := hazard as Area2D
			if int(area2d.collision_layer) == 32 and area2d.is_in_group("hazard_pit"):
				has_hazard = true
		if not has_hazard:
			_fail(area_id + ": no hazard_pit Area2D on layer 32")

		# Layout anchor checks.
		var anchors: Dictionary = node.get_meta("layout_anchors")
		for key in ["warps", "question_blocks", "coins", "enemies"]:
			if not anchors.has(key):
				_fail(area_id + ": layout_anchors missing '" + key + "'")
			elif (anchors[key] as Array).is_empty():
				_fail(area_id + ": layout_anchors['" + key + "'] is empty")

		# Warp target validity.
		for warp in anchors.get("warps", []):
			var w: Dictionary = warp
			var target_area := str(w.get("target_area", ""))
			var target_spawn := str(w.get("target_spawn", ""))
			if not _area_registry.has_area(target_area):
				_fail(area_id + ": warp '" + str(w.get("name", "")) + "' targets unknown area " + target_area)
			elif not _area_registry.get_area(target_area)["spawn_points"].has(target_spawn):
				_fail(area_id + ": warp '" + str(w.get("name", "")) + "' targets missing spawn " + target_spawn)

	# No two world bounds overlap.
	for i in range(expected_ids.size()):
		for j in range(i + 1, expected_ids.size()):
			var a: Rect2 = _area_registry.get_world_bounds(expected_ids[i])
			var b: Rect2 = _area_registry.get_world_bounds(expected_ids[j])
			var overlaps := b.position.x < a.end.x and a.position.x < b.end.x \
					and b.position.y < a.end.y and a.position.y < b.end.y
			if overlaps:
				_fail("world bounds overlap: " + expected_ids[i] + " vs " + expected_ids[j])

	# Cleanup.
	for area_id in areas:
		var node: Node2D = areas[area_id]
		root.remove_child(node)
		node.free()
	if is_instance_valid(_area_registry):
		root.remove_child(_area_registry)
		_area_registry.free()

	if _ok:
		print("PASS: M04")
	else:
		print("FAIL: M04 assertions failed")
	quit(0 if _ok else 1)