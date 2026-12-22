extends StaticBody2D
class_name OnOffSwitch

## SMW-style ON/OFF switch (M29). Punched/bumped from below it toggles the
## shared per-area ON/OFF state, which drives DottedBlock solidification and
## any dotted-track sections listening via apply_on_off_state().

signal state_toggled(area_id: String, is_on: bool, peer_id: int)

## Static per-area registry. area_id -> bool (true = ON/Red, false = OFF/Blue).
static var area_states: Dictionary = {}

const COLOR_ON := Color("#e03830")   # retro red
const COLOR_OFF := Color("#3878e8")  # retro blue

@export var area_id: String = "hub_meadow"
@export var cooldown_sec: float = 0.25
var _cooldown: float = 0.0

var _shape: CollisionShape2D = null
var _face: ColorRect = null
var _label: Label = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 1  # Layer 1: World
	collision_mask = 0

	_shape = CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(16.0, 16.0)
	_shape.shape = rect_shape
	add_child(_shape)

	_face = ColorRect.new()
	_face.position = Vector2(-8.0, -8.0)
	_face.size = Vector2(16.0, 16.0)
	add_child(_face)

	_label = Label.new()
	_label.position = Vector2(-8.0, -7.0)
	_label.size = Vector2(16.0, 14.0)
	_label.add_theme_font_size_override("font_size", 8)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_label)

	_refresh_visual()

func _physics_process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)

# ------------------------------------------------------------------ state API

static func is_area_on(p_area_id: String) -> bool:
	return bool(area_states.get(p_area_id, true))

static func set_area_state(p_area_id: String, on_state: bool) -> void:
	area_states[p_area_id] = on_state

func _refresh_visual() -> void:
	var on_state := is_area_on(area_id)
	if _face != null:
		_face.color = COLOR_ON if on_state else COLOR_OFF
	if _label != null:
		_label.text = "ON" if on_state else "OFF"

## Bumps the switch on behalf of peer_id. Returns true when the toggle fires.
func hit_from_below(peer_id: int, area_root: Node = null) -> bool:
	if _cooldown > 0.0:
		return false
	_cooldown = cooldown_sec
	var next_state := not is_area_on(area_id)
	set_area_state(area_id, next_state)
	_refresh_visual()
	if area_root != null:
		for child in area_root.get_children():
			if child.has_method("apply_on_off_state"):
				child.call("apply_on_off_state", next_state)
	state_toggled.emit(area_id, next_state, peer_id)
	return true