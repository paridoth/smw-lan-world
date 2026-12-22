extends StaticBody2D
class_name SwitchPalaceBlock

## SMW-style Switch Palace block (M30). Either the giant stompable button in
## a Switch Palace room (is_giant_switch) or a dotted-block that live-appears
## in stages once its color's palace is unlocked. Listens to WorldState for
## instant global unlock propagation.

const PALACE_COLORS: Dictionary = {
	"yellow": Color("#f8d830"),
	"green": Color("#48c840"),
	"red": Color("#e03830"),
	"blue": Color("#3878e8")
}

@export var palace_color: String = "yellow" # 'yellow', 'green', 'red', 'blue'
@export var is_giant_switch: bool = false   # true = giant stompable Switch Palace button
var is_solid: bool = false

var _shape: CollisionShape2D = null
var _face: ColorRect = null
var _ws: Node = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_mask = 0
	_shape = CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	if is_giant_switch:
		rect_shape.size = Vector2(32.0, 24.0) # giant button footprint
	else:
		rect_shape.size = Vector2(16.0, 16.0) # dotted stage block
	_shape.shape = rect_shape
	add_child(_shape)

	_face = ColorRect.new()
	var face_size := Vector2(32.0, 24.0) if is_giant_switch else Vector2(16.0, 16.0)
	_face.position = -face_size * 0.5
	_face.size = face_size
	_face.color = PALACE_COLORS.get(palace_color, PALACE_COLORS["yellow"])
	add_child(_face)

	var global_ws := get_node_or_null("/root/WorldState")
	if global_ws != null:
		bind_world_state(global_ws)
	else:
		# No WorldState available yet: start unsolid until bound.
		is_solid = false
		collision_layer = 0

# ------------------------------------------------------------------ binding

## Explicitly binds a WorldState node (also used by headless tests). Connects
## switch_palace_unlocked and syncs solidity immediately.
func bind_world_state(ws: Node) -> void:
	if _ws != null and _ws != ws:
		if _ws.is_connected("switch_palace_unlocked", Callable(self, "_on_switch_unlocked")):
			_ws.disconnect("switch_palace_unlocked", Callable(self, "_on_switch_unlocked"))
	_ws = ws
	if not _ws.is_connected("switch_palace_unlocked", Callable(self, "_on_switch_unlocked")):
		_ws.connect("switch_palace_unlocked", Callable(self, "_on_switch_unlocked"))
	sync_from_world_state()

func sync_from_world_state() -> void:
	if _ws == null:
		return
	apply_unlocked(bool(_ws.call("is_switch_unlocked", palace_color)))

func _on_switch_unlocked(color_name: String, unlocked_by_peer: int) -> void:
	if color_name == palace_color:
		apply_unlocked(true)

# ------------------------------------------------------------------ interaction

## Stomps the giant Switch Palace button on behalf of peer_id. Returns true
## when the unlock actually fires (false for non-giant or already unlocked).
func stomp_giant_switch(peer_id: int, ws: Node = null) -> bool:
	if not is_giant_switch:
		return false
	var target: Node = ws if ws != null else _ws
	if target == null:
		target = get_node_or_null("/root/WorldState")
	if target == null:
		return false
	return bool(target.call("unlock_switch_palace", palace_color, peer_id))

# ------------------------------------------------------------------ state application

func apply_unlocked(unlocked: bool) -> void:
	if is_giant_switch:
		if unlocked:
			# Squashed-button look: flatten vertically.
			if _face != null:
				_face.scale = Vector2(1.0, 0.5)
				_face.position.y = -(_face.size.y * _face.scale.y) * 0.5
			collision_layer = 1
		else:
			if _face != null:
				_face.scale = Vector2.ONE
				_face.position.y = -_face.size.y * 0.5
			collision_layer = 0
			is_solid = false
		return
	is_solid = unlocked
	collision_layer = 1 if unlocked else 0
	if _face != null:
		_face.modulate.a = 1.0 if unlocked else 0.25