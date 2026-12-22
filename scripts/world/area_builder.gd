extends RefCounted
class_name AreaBuilder

# Procedural 16x16-tile generic area builder.
# Builds distinct, playable test areas for every entry in AreaRegistry,
# positioned at the deterministic spatial-grid world_offset of each slot.

const TILE: int = 16

static func build_area(area_id: String, area_registry: Node) -> Node2D:
	var data: Dictionary = area_registry.get_area(area_id)
	var bounds: Rect2 = data["bounds"]
	var theme: Dictionary = data["theme"]

	var root := Node2D.new()
	root.name = "Area_" + area_id
	root.position = area_registry.get_world_offset(area_id)
	root.set_meta("area_id", area_id)

	_add_sky_background(root, bounds, theme)
	match area_id:
		"hub_meadow":
			_build_hub_meadow(root, bounds, theme)
		"sunlit_plains":
			_build_sunlit_plains(root, bounds, theme)
		"crystal_cavern":
			_build_crystal_cavern(root, bounds, theme)
		"sky_bridges":
			_build_sky_bridges(root, bounds, theme)

	_add_boundary_walls(root, bounds)
	_add_pit_hazard(root, bounds)
	root.set_meta("layout_anchors", _build_layout_anchors(area_id))
	return root


static func build_all_areas(parent: Node, area_registry: Node) -> Dictionary:
	var areas: Dictionary = {}
	for area_id in area_registry.get_all_area_ids():
		var area_node := build_area(area_id, area_registry)
		parent.add_child(area_node)
		areas[area_id] = area_node
	return areas


# ---------------------------------------------------------------------------
# Terrain primitives
# ---------------------------------------------------------------------------

static func _add_solid(parent: Node2D, rect: Rect2, theme: Dictionary) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = rect.size
	shape.shape = rect_shape
	shape.position = rect.get_center()
	body.add_child(shape)

	var dirt := ColorRect.new()
	dirt.color = theme["dirt"]
	dirt.position = rect.position
	dirt.size = rect.size
	parent.add_child(dirt)

	if rect.size.y > 4.0:
		var grass := ColorRect.new()
		grass.color = theme["ground"]
		grass.position = Vector2(rect.position.x, rect.position.y)
		grass.size = Vector2(rect.size.x, 4.0)
		parent.add_child(grass)


static func _add_slope(parent: Node2D, left_x: float, right_x: float, left_y: float, right_y: float, base_y: float, theme: Dictionary) -> StaticBody2D:
	# M11 — 45°/26.5° walkable slope: solid wedge from the surface down to base_y.
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)

	var points := PackedVector2Array([
		Vector2(left_x, left_y),
		Vector2(right_x, right_y),
		Vector2(right_x, base_y),
		Vector2(left_x, base_y)
	])
	var poly := CollisionPolygon2D.new()
	poly.polygon = points
	body.add_child(poly)

	# Matching dirt fill under the slope surface.
	var dirt := Polygon2D.new()
	dirt.color = theme["dirt"]
	dirt.polygon = PackedVector2Array([
		Vector2(left_x, left_y),
		Vector2(right_x, right_y),
		Vector2(right_x, base_y),
		Vector2(left_x, base_y)
	])
	parent.add_child(dirt)

	# Grass strip along the top slope surface.
	var grass := Polygon2D.new()
	grass.color = theme["ground"]
	grass.polygon = PackedVector2Array([
		Vector2(left_x, left_y),
		Vector2(right_x, right_y),
		Vector2(right_x, right_y + 4.0),
		Vector2(left_x, left_y + 4.0)
	])
	parent.add_child(grass)
	return body


static func _add_oneway(parent: Node2D, rect: Rect2, theme: Dictionary) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	parent.add_child(body)

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = rect.size
	shape.shape = rect_shape
	shape.position = rect.get_center()
	shape.one_way_collision = true
	body.add_child(shape)

	var bar := ColorRect.new()
	bar.color = theme["dirt"].darkened(0.15)
	bar.position = rect.position
	bar.size = Vector2(rect.size.x, rect.size.y)
	parent.add_child(bar)

	var trim := ColorRect.new()
	trim.color = theme["accent"]
	trim.position = rect.position
	trim.size = Vector2(rect.size.x, 3.0)
	parent.add_child(trim)


static func _add_invisible_wall(parent: Node2D, x: float, top: float, bottom: float) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(TILE, bottom - top)
	shape.shape = rect_shape
	shape.position = Vector2(x + TILE * 0.5, (top + bottom) * 0.5)
	body.add_child(shape)


static func _add_boundary_walls(parent: Node2D, bounds: Rect2) -> void:
	# Invisible walls at local x=0 and x=bounds.size.x keep players inside
	# their spatial island instead of wandering into neighbouring slots.
	_add_invisible_wall(parent, -TILE, -bounds.size.y, bounds.end.y + 64.0)
	_add_invisible_wall(parent, bounds.end.x, -bounds.size.y, bounds.end.y + 64.0)


static func _add_pit_hazard(parent: Node2D, bounds: Rect2) -> void:
	var hazard := Area2D.new()
	hazard.name = "PitHazard"
	hazard.collision_layer = 32
	hazard.collision_mask = 4
	parent.add_child(hazard)
	hazard.add_to_group("hazard_pit")

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(bounds.size.x + 64.0, 96.0)
	shape.shape = rect_shape
	shape.position = Vector2(bounds.get_center().x, bounds.end.y + 32.0)
	hazard.add_child(shape)


static func _add_sky_background(parent: Node2D, bounds: Rect2, theme: Dictionary) -> void:
	var sky := ColorRect.new()
	sky.color = theme["sky"]
	sky.position = bounds.position - Vector2(64.0, 128.0)
	sky.size = bounds.size + Vector2(128.0, 256.0)
	sky.z_index = -10
	parent.add_child(sky)


static func _add_deco(parent: Node2D, rect: Rect2, color: Color, rot_deg: float = 0.0) -> void:
	var deco := ColorRect.new()
	deco.color = color
	deco.position = rect.position
	deco.size = rect.size
	if rot_deg != 0.0:
		deco.rotation_degrees = rot_deg
	deco.z_index = -5
	parent.add_child(deco)


# ---------------------------------------------------------------------------
# Area layouts
# ---------------------------------------------------------------------------

static func _build_hub_meadow(parent: Node2D, bounds: Rect2, theme: Dictionary) -> void:
	# Distant meadow hills behind the plaza.
	var hill: Color = theme["ground"].darkened(0.35)
	_add_deco(parent, Rect2(128, 400, 320, 80), hill)
	_add_deco(parent, Rect2(860, 384, 420, 96), hill)

	# Welcoming flat plaza floor (top surface at y=480).
	_add_solid(parent, Rect2(0, 480, bounds.size.x, bounds.size.y - 480.0), theme)
	# Stepped platforms flanking the plaza centre.
	_add_solid(parent, Rect2(320, 432, 128, 48), theme)
	_add_solid(parent, Rect2(1060, 432, 128, 48), theme)
	# Central elevated gazebo ledge (one-way so players jump up through it).
	_add_oneway(parent, Rect2(608, 352, 224, 16), theme)
	# Cloud ledge under the sky-warp arrival spawn at (960, 288).
	_add_oneway(parent, Rect2(896, 320, 128, 16), theme)


static func _build_sunlit_plains(parent: Node2D, bounds: Rect2, theme: Dictionary) -> void:
	# Rolling background hills.
	var hill: Color = theme["ground"].darkened(0.3)
	_add_deco(parent, Rect2(560, 416, 380, 64), hill)
	_add_deco(parent, Rect2(1240, 384, 480, 96), hill)

	# Long running runway floor with a mid-stage jumpable pit gap (x 832..960).
	_add_solid(parent, Rect2(0, 480, 832, bounds.size.y - 480.0), theme)
	_add_solid(parent, Rect2(960, 480, bounds.size.x - 960.0, bounds.size.y - 480.0), theme)
	# Stepped hills for running/P-Meter launches.
	_add_solid(parent, Rect2(352, 432, 64, 48), theme)
	_add_solid(parent, Rect2(416, 400, 64, 80), theme)
	# M11 slopes: a gentle 26.5° ramp (rise 32 over run 64) onto a plateau,
	# plus a steep 45° slope (rise 48 over run 48). Both sit clear of every
	# spawn point (x=128, x=1760), warp portals (x=240, x=1864), and the pit.
	_add_slope(parent, 592.0, 656.0, 480.0, 448.0, bounds.end.y, theme)
	_add_solid(parent, Rect2(656.0, 448.0, 128.0, bounds.size.y - 448.0), theme)
	_add_slope(parent, 1472.0, 1520.0, 480.0, 432.0, bounds.end.y, theme)
	_add_solid(parent, Rect2(1520.0, 432.0, 96.0, bounds.size.y - 432.0), theme)
	# One-way floating ledges over the runway.
	_add_oneway(parent, Rect2(592, 368, 96, 16), theme)
	_add_oneway(parent, Rect2(1184, 384, 96, 16), theme)
	_add_oneway(parent, Rect2(1440, 320, 96, 16), theme)


static func _build_crystal_cavern(parent: Node2D, bounds: Rect2, theme: Dictionary) -> void:
	var rock: Color = theme["dirt"]
	# Glowing crystal accent pillars in the background.
	for i in range(5):
		var cx := 200.0 + float(i) * 300.0
		_add_deco(parent, Rect2(cx, 160.0 + fmod(cx, 48.0), 20.0, 320.0), theme["accent"], 8.0 - float(i % 3) * 8.0)

	# Enclosed stone ceiling and floor (floor top at y=480).
	_add_solid(parent, Rect2(0, 0, bounds.size.x, 48.0), theme)
	_add_solid(parent, Rect2(0, 480, bounds.size.x, bounds.size.y - 480.0), theme)
	# Multi-tiered subterranean stone shelves.
	_add_solid(parent, Rect2(320, 416, 96, 64), theme)
	_add_solid(parent, Rect2(1024, 416, 96, 64), theme)
	_add_solid(parent, Rect2(1216, 352, 96, 128), theme)
	# Vertical one-way climb shelves.
	_add_oneway(parent, Rect2(176, 416, 96, 16), theme)
	_add_oneway(parent, Rect2(288, 352, 96, 16), theme)
	_add_oneway(parent, Rect2(400, 288, 96, 16), theme)
	# Ledge under the sky-warp arrival spawn at (800, 224).
	_add_oneway(parent, Rect2(736, 256, 128, 16), theme)
	# Upper shelf reachable from the climb chain.
	_add_oneway(parent, Rect2(528, 224, 96, 16), theme)


static func _build_sky_bridges(parent: Node2D, bounds: Rect2, theme: Dictionary) -> void:
	# Distant drifting clouds.
	var cloud := Color("#ffffff")
	cloud.a = 0.55
	_add_deco(parent, Rect2(180, 120, 220, 32), cloud)
	_add_deco(parent, Rect2(760, 88, 300, 40), cloud)
	_add_deco(parent, Rect2(1320, 150, 260, 32), cloud)

	# Floating islands over open sky (tops at y=512; spawns at y=480 land here).
	_add_solid(parent, Rect2(0, 512, 336, bounds.size.y - 512.0), theme)
	_add_solid(parent, Rect2(608, 512, 256, bounds.size.y - 512.0), theme)
	_add_solid(parent, Rect2(1088, 512, 256, bounds.size.y - 512.0), theme)
	_add_solid(parent, Rect2(1472, 512, bounds.size.x - 1472.0, bounds.size.y - 512.0), theme)
	# Stacked one-way cloud bridges over the gaps.
	_add_oneway(parent, Rect2(368, 464, 192, 16), theme)
	_add_oneway(parent, Rect2(400, 416, 128, 16), theme)
	_add_oneway(parent, Rect2(896, 448, 160, 16), theme)
	_add_oneway(parent, Rect2(928, 400, 96, 16), theme)
	# Elevated vantage ledges.
	_add_oneway(parent, Rect2(672, 352, 128, 16), theme)
	_add_oneway(parent, Rect2(1152, 400, 96, 16), theme)


# ---------------------------------------------------------------------------
# Layout anchors (warp portals, interactive blocks, coins, enemies)
# ---------------------------------------------------------------------------

static func _coin_arc(x_tile: int, y_tile: int, span: int, rise: int) -> Array[Vector2]:
	var arc: Array[Vector2] = []
	for i in range(span + 1):
		var t := float(i) / float(maxi(span, 1))
		var lift := int(round(sin(t * PI) * float(rise)))
		arc.append(_tile_pos(x_tile + i, y_tile - lift))
	return arc


static func _tile_pos(x_tile: int, y_tile: int) -> Vector2:
	return Vector2(float(x_tile) * TILE + 8.0, float(y_tile) * TILE + 8.0)


static func _build_layout_anchors(area_id: String) -> Dictionary:
	var anchors := {}
	anchors["warps"] = _build_warps(area_id)

	var question_blocks: Array[Vector2] = []
	var brick_blocks: Array[Vector2] = []
	var coins: Array[Vector2] = []
	var enemies: Array[Vector2] = []

	match area_id:
		"hub_meadow":
			question_blocks.assign([_tile_pos(16, 27), _tile_pos(34, 24), _tile_pos(58, 24), _tile_pos(74, 27)])
			brick_blocks.assign([_tile_pos(30, 27), _tile_pos(31, 27), _tile_pos(60, 27), _tile_pos(61, 27)])
			coins.append_array(_coin_arc(38, 25, 8, 4))
			coins.append_array(_coin_arc(20, 21, 6, 3))
			# Ground patrols kept well clear of every hub spawn point.
			enemies.assign([_tile_pos(26, 29), _tile_pos(50, 29), _tile_pos(80, 29)])
		"sunlit_plains":
			question_blocks.assign([_tile_pos(14, 27), _tile_pos(36, 22), _tile_pos(56, 26), _tile_pos(78, 24), _tile_pos(104, 26)])
			brick_blocks.assign([_tile_pos(44, 24), _tile_pos(45, 24), _tile_pos(90, 27), _tile_pos(110, 22), _tile_pos(111, 22)])
			# Inviting arcs, including one bridging the pit gap.
			coins.append_array(_coin_arc(50, 24, 10, 6))
			coins.append_array(_coin_arc(70, 22, 8, 5))
			coins.append_array(_coin_arc(96, 26, 6, 3))
			enemies.assign([_tile_pos(24, 29), _tile_pos(70, 29), _tile_pos(108, 29)])
		"crystal_cavern":
			question_blocks.assign([_tile_pos(22, 25), _tile_pos(44, 21), _tile_pos(68, 25), _tile_pos(88, 23)])
			brick_blocks.assign([_tile_pos(36, 27), _tile_pos(37, 27), _tile_pos(58, 20), _tile_pos(59, 20), _tile_pos(92, 27)])
			coins.append_array(_coin_arc(12, 26, 7, 4))
			coins.append_array(_coin_arc(30, 20, 8, 4))
			coins.append_array(_coin_arc(74, 24, 9, 5))
			enemies.assign([_tile_pos(16, 29), _tile_pos(56, 29), _tile_pos(94, 29)])
		"sky_bridges":
			question_blocks.assign([_tile_pos(28, 25), _tile_pos(44, 21), _tile_pos(62, 24), _tile_pos(80, 27)])
			brick_blocks.assign([_tile_pos(38, 22), _tile_pos(39, 22), _tile_pos(56, 19), _tile_pos(70, 24), _tile_pos(88, 22)])
			coins.append_array(_coin_arc(24, 25, 9, 5))
			coins.append_array(_coin_arc(48, 20, 10, 6))
			coins.append_array(_coin_arc(84, 24, 7, 4))
			enemies.assign([_tile_pos(38, 31), _tile_pos(66, 31), _tile_pos(92, 31)])

	anchors["question_blocks"] = question_blocks
	anchors["brick_blocks"] = brick_blocks
	anchors["coins"] = coins
	anchors["enemies"] = enemies
	return anchors


static func _build_warps(area_id: String) -> Array[Dictionary]:
	var warps: Array[Dictionary] = []
	match area_id:
		"hub_meadow":
			warps.append({"name": "warp_hub_to_plains", "pos": Vector2(560.0, 464.0), "target_area": "sunlit_plains", "target_spawn": "from_hub", "style": "pipe", "label": "East Pipe -> Sunlit Plains"})
			warps.append({"name": "warp_hub_to_cavern", "pos": Vector2(720.0, 464.0), "target_area": "crystal_cavern", "target_spawn": "from_hub", "style": "door", "label": "Cave Door -> Crystal Cavern"})
			warps.append({"name": "warp_hub_to_sky", "pos": Vector2(1200.0, 464.0), "target_area": "sky_bridges", "target_spawn": "from_hub", "style": "pipe", "label": "Sky Pipe -> Sky Bridges"})
		"sunlit_plains":
			warps.append({"name": "warp_plains_to_hub", "pos": Vector2(240.0, 464.0), "target_area": "hub_meadow", "target_spawn": "from_plains", "style": "pipe", "label": "West Pipe -> Yoshi Hub"})
			warps.append({"name": "warp_plains_to_cavern", "pos": Vector2(1864.0, 464.0), "target_area": "crystal_cavern", "target_spawn": "from_plains", "style": "door", "label": "Mine Door -> Crystal Cavern"})
		"crystal_cavern":
			warps.append({"name": "warp_cavern_to_hub", "pos": Vector2(200.0, 464.0), "target_area": "hub_meadow", "target_spawn": "from_cavern", "style": "door", "label": "Hub Door -> Yoshi Hub"})
			warps.append({"name": "warp_cavern_to_plains", "pos": Vector2(1528.0, 464.0), "target_area": "sunlit_plains", "target_spawn": "from_cavern", "style": "pipe", "label": "East Pipe -> Sunlit Plains"})
			warps.append({"name": "warp_cavern_to_sky", "pos": Vector2(816.0, 240.0), "target_area": "sky_bridges", "target_spawn": "from_cavern", "style": "pipe", "label": "High Pipe -> Sky Bridges"})
		"sky_bridges":
			warps.append({"name": "warp_sky_to_hub", "pos": Vector2(160.0, 496.0), "target_area": "hub_meadow", "target_spawn": "from_sky", "style": "pipe", "label": "Down Pipe -> Yoshi Hub"})
			warps.append({"name": "warp_sky_to_cavern", "pos": Vector2(1696.0, 496.0), "target_area": "crystal_cavern", "target_spawn": "from_sky", "style": "door", "label": "Chasm Door -> Crystal Cavern"})
	return warps