extends "res://scripts/enemies/enemy_base.gd"
class_name Rex

signal squished()

const WALK_SPEED: float = 46.0
const SQUISHED_SPEED: float = 96.0

var is_squished: bool = false
var _visual: ColorRect = null

func _ready() -> void:
	enemy_type = "rex"
	max_hp = 2
	super()
	_visual = ColorRect.new()
	_visual.color = Color("#9048b8")
	_visual.custom_minimum_size = Vector2(16.0, 24.0)
	_visual.size = Vector2(16.0, 24.0)
	_visual.position = Vector2(-8.0, -24.0)
	add_child(_visual)

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	if source == "spin_stomp" or source == "shell" or source == "star" or source == "yoshi_eat":
		hp = 1
	elif source == "stomp" and not is_squished:
		is_squished = true
		_update_visual()
		squished.emit()
	return super.apply_hit(source, by_peer_id, combo_index)

func _update_visual() -> void:
	if _visual == null:
		return
	var h: float = 12.0 if is_squished else 24.0
	_visual.size = Vector2(16.0, h)
	_visual.position.y = -h

func step_rex(delta: float) -> void:
	if is_defeated or not is_active:
		return
	var spd: float = SQUISHED_SPEED if is_squished else WALK_SPEED
	velocity.x = spd * float(facing)
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
	move_and_slide()
	if is_on_wall():
		facing = -facing