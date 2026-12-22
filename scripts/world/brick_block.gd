extends StaticBody2D
class_name BrickBlock

## Synced interactive SMW brick (M08). Bumped from below it wobbles; with
## can_break enabled (e.g. powered-up Mario) the bump shatters it.

signal block_bumped(peer_id: int)
signal block_broken(peer_id: int)

const COLOR_BRICK := Color("#b85828")
const COLOR_MORTAR := Color("#f0d8b8")

@export var block_id: String = ""
var is_broken: bool = false

var _shape: CollisionShape2D = null
var _visuals: Node2D = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 1  # Layer 1: World
	collision_mask = 0
	name = block_id if not block_id.is_empty() else name

	_shape = CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(16.0, 16.0)
	_shape.shape = rect_shape
	add_child(_shape)

	_visuals = _build_brick_visual()
	add_child(_visuals)

	_build_bump_sensor()

func _build_brick_visual() -> Node2D:
	var container := Node2D.new()
	container.name = "Visuals"

	var base := ColorRect.new()
	base.color = COLOR_BRICK
	base.position = Vector2(-8.0, -8.0)
	base.size = Vector2(16.0, 16.0)
	container.add_child(base)

	# Mortar lines: two horizontal courses plus staggered vertical joints.
	var mortar_h_1 := ColorRect.new()
	mortar_h_1.color = COLOR_MORTAR
	mortar_h_1.position = Vector2(-8.0, -3.0)
	mortar_h_1.size = Vector2(16.0, 1.0)
	container.add_child(mortar_h_1)

	var mortar_h_2 := ColorRect.new()
	mortar_h_2.color = COLOR_MORTAR
	mortar_h_2.position = Vector2(-8.0, 3.0)
	mortar_h_2.size = Vector2(16.0, 1.0)
	container.add_child(mortar_h_2)

	var mortar_v := ColorRect.new()
	mortar_v.color = COLOR_MORTAR
	mortar_v.position = Vector2(-0.5, -8.0)
	mortar_v.size = Vector2(1.0, 5.0)
	container.add_child(mortar_v)

	var mortar_v2 := ColorRect.new()
	mortar_v2.color = COLOR_MORTAR
	mortar_v2.position = Vector2(-4.0, -3.0)
	mortar_v2.size = Vector2(1.0, 6.0)
	container.add_child(mortar_v2)

	var mortar_v3 := ColorRect.new()
	mortar_v3.color = COLOR_MORTAR
	mortar_v3.position = Vector2(4.0, 2.0)
	mortar_v3.size = Vector2(1.0, 6.0)
	container.add_child(mortar_v3)

	return container

func _build_bump_sensor() -> void:
	var sensor := Area2D.new()
	sensor.name = "BumpSensor"
	sensor.collision_layer = 16  # Layer 5: Interactable
	sensor.collision_mask = 4    # Layer 3: Player
	sensor.monitoring = true
	add_child(sensor)

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(12.0, 4.0)
	shape.shape = rect_shape
	shape.position = Vector2(0.0, 9.0)
	sensor.add_child(shape)

	sensor.body_entered.connect(_on_bump_body_entered)

func _on_bump_body_entered(body: Node) -> void:
	if not body is CharacterBody2D:
		return
	if (body as CharacterBody2D).velocity.y >= 0.0:
		return
	var local_id := get_multiplayer().get_unique_id() if get_multiplayer() != null else 1
	hit_from_below(local_id, false)

# ------------------------------------------------------------------ public API

## Bumps the brick on behalf of peer_id. With can_break=true the brick shatters.
func hit_from_below(peer_id: int, can_break: bool = false) -> bool:
	if is_broken:
		return false
	if can_break:
		is_broken = true
		if _shape != null:
			_shape.set_deferred("disabled", true)
		if _visuals != null:
			_visuals.visible = false
		block_broken.emit(peer_id)
		return true
	block_bumped.emit(peer_id)
	return true

## Instantiates one BrickBlock per layout anchor entry of an AreaBuilder area node.
const SELF_PATH := "res://scripts/world/brick_block.gd"

static func spawn_for_area(area_node: Node2D) -> Array:
	var blocks: Array = []
	if area_node == null:
		return blocks
	var anchors: Dictionary = area_node.get_meta("layout_anchors", {})
	var positions: Array = anchors.get("brick_blocks", []) if anchors.has("brick_blocks") else []
	for i in range(positions.size()):
		var block: BrickBlock = (load(SELF_PATH) as GDScript).new()
		block.block_id = "%s_b%d" % [str(area_node.name), i]
		area_node.add_child(block)  # _ready() runs here (parent is in tree)
		block.position = positions[i]
		blocks.append(block)
	return blocks