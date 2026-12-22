extends StaticBody2D
class_name QuestionBlock

## Synced interactive QuestionBlock (M08).
## Golden SMW-style block that bumps from below, awards +1 coin per peer
## (or globally when the 'shared_pickups' party rule is enabled), and
## switches to a used brown tint once spent.

signal block_hit(peer_id: int, reward_type: String)

const COLOR_FRESH := Color("#f8c820")
const COLOR_USED := Color("#785838")

@export var block_id: String = ""
@export var reward_type: String = "coin"
var is_used: bool = false
var _used_by_peers: Dictionary = {}  # peer_id (int) -> true

var _visual: ColorRect = null
var _label: Label = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 1  # Layer 1: World
	collision_mask = 0
	name = block_id if not block_id.is_empty() else name

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(16.0, 16.0)
	shape.shape = rect_shape
	add_child(shape)

	_visual = ColorRect.new()
	_visual.color = COLOR_FRESH
	_visual.position = Vector2(-8.0, -8.0)
	_visual.size = Vector2(16.0, 16.0)
	add_child(_visual)

	var outline := ColorRect.new()
	outline.color = Color("#583010")
	outline.position = Vector2(-8.0, -8.0)
	outline.size = Vector2(16.0, 2.0)
	_visual.add_child(outline)

	var label := Label.new()
	label.text = "?"
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", Color("#583010"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = Vector2(-8.0, -7.0)
	label.size = Vector2(16.0, 16.0)
	add_child(label)
	_label = label

	_build_bump_sensor()

# ------------------------------------------------------------------ bump sensor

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
		return  # Only upward-moving players bump the block from below.
	var local_id := get_multiplayer().get_unique_id() if get_multiplayer() != null else 1
	var nm: Node = null
	if get_tree() != null:
		nm = get_tree().root.get_node_or_null("NetworkManager")
	hit_from_below(local_id, nm)

# ------------------------------------------------------------------ public API

## Bumps the block on behalf of peer_id. Returns true when the hit yields a reward.
func hit_from_below(peer_id: int, network_manager: Node = null) -> bool:
	var shared := _resolve_shared_pickups(network_manager)
	if shared:
		if is_used:
			return false
		is_used = true
	else:
		if _used_by_peers.has(peer_id):
			return false
		_used_by_peers[peer_id] = true

	if network_manager != null:
		network_manager.call("add_coin_for_player", peer_id, 1)

	_refresh_visual()
	block_hit.emit(peer_id, reward_type)
	return true

static func _resolve_shared_pickups(network_manager: Node) -> bool:
	if network_manager == null:
		return false
	var rules: Variant = network_manager.get("party_rules")
	if not rules is Dictionary:
		return false
	var value: Variant = (rules as Dictionary).get("shared_pickups", false)
	return bool(value)

func _refresh_visual() -> void:
	var local_id := get_multiplayer().get_unique_id() if get_multiplayer() != null else -1
	if is_used or _used_by_peers.has(local_id):
		if _visual != null:
			_visual.color = COLOR_USED
		if _label != null:
			_label.text = ""

## Instantiates one QuestionBlock per layout anchor entry of an AreaBuilder area node.
const SELF_PATH := "res://scripts/world/question_block.gd"

static func spawn_for_area(area_node: Node2D) -> Array:
	var blocks: Array = []
	if area_node == null:
		return blocks
	var anchors: Dictionary = area_node.get_meta("layout_anchors", {})
	var positions: Array = anchors.get("question_blocks", []) if anchors.has("question_blocks") else []
	for i in range(positions.size()):
		var block: QuestionBlock = (load(SELF_PATH) as GDScript).new()
		block.block_id = "%s_q%d" % [str(area_node.name), i]
		area_node.add_child(block)  # _ready() runs here (parent is in tree)
		block.position = positions[i]
		blocks.append(block)
	return blocks