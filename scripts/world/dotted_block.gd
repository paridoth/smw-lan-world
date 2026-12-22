extends StaticBody2D
class_name DottedBlock

## SMW-style dotted-line block (M29). Solidifies or opens live based on the
## area's ON/OFF state, driven by OnOffSwitch via apply_on_off_state().

const COLOR_ON := Color("#e03830")   # retro red (#e03830)
const COLOR_OFF := Color("#3878e8")  # retro blue (#3878e8)
const ALPHA_OPEN := 0.28             # faint translucent dotted-outline look

@export var active_when_on: bool = true  # true = Red ON-block, false = Blue OFF-block
var is_solid: bool = true

var _shape: CollisionShape2D = null
var _face: ColorRect = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	_shape = CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(16.0, 16.0)
	_shape.shape = rect_shape
	add_child(_shape)

	_face = ColorRect.new()
	_face.position = Vector2(-8.0, -8.0)
	_face.size = Vector2(16.0, 16.0)
	_face.color = COLOR_ON if active_when_on else COLOR_OFF
	add_child(_face)

	apply_on_off_state(true)

# ------------------------------------------------------------------ public API

## Live solidify/open driven by the area ON/OFF state.
func apply_on_off_state(is_on: bool) -> void:
	is_solid = (is_on == active_when_on)
	collision_layer = 1 if is_solid else 0
	if _face != null:
		_face.modulate.a = 1.0 if is_solid else ALPHA_OPEN