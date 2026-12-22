extends "res://scripts/enemies/enemy_base.gd"
class_name Galoomba

signal flipped_stunned()
signal recovered_from_flip()

const WALK_SPEED: float = 42.0
const PARACHUTE_FALL_SPEED: float = 40.0
const STUN_DURATION: float = 4.5

var has_parachute: bool = false
var is_flipped: bool = false
var stun_timer: float = 0.0
# Delta-accumulated oscillation phase (NOT wall-clock Time.get_ticks_msec):
# keeps Paragoomba drift deterministic for headless tests and netplay.
var _osc_phase: float = 0.0

func _ready() -> void:
	enemy_type = "paragoomba" if has_parachute else "galoomba"
	super()
	var body := ColorRect.new()
	body.color = Color("#a05828")
	body.custom_minimum_size = Vector2(14.0, 14.0)
	body.size = Vector2(14.0, 14.0)
	body.position = Vector2(-7.0, -14.0)
	add_child(body)
	if has_parachute:
		var canopy := ColorRect.new()
		canopy.color = Color.WHITE
		canopy.custom_minimum_size = Vector2(18.0, 6.0)
		canopy.size = Vector2(18.0, 6.0)
		canopy.position = Vector2(-9.0, -24.0)
		add_child(canopy)

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	if source == "stomp" and not is_flipped:
		is_flipped = true
		stun_timer = STUN_DURATION
		has_parachute = false
		collision_layer = 64
		flipped_stunned.emit()
		return {"result": "flipped", "points": 100, "is_1up": false}
	return super.apply_hit(source, by_peer_id, combo_index)

func step_galoomba(delta: float) -> void:
	if is_defeated or not is_active:
		return
	if is_flipped:
		stun_timer -= delta
		velocity.x = 0.0
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
		move_and_slide()
		if stun_timer <= 0.0:
			is_flipped = false
			collision_layer = 8
			recovered_from_flip.emit()
		return
	if has_parachute:
		velocity.y = PARACHUTE_FALL_SPEED
		_osc_phase += delta * 4.0 # 4 rad/s ~= original 0.004 rad/ms wall-clock rate
		velocity.x = sin(_osc_phase) * 30.0
		move_and_slide()
		if is_on_floor():
			has_parachute = false
		return
	velocity.x = WALK_SPEED * float(facing)
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
	move_and_slide()
	if is_on_wall():
		facing = -facing