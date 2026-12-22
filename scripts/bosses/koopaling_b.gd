extends "res://scripts/bosses/boss_base.gd"
class_name KoopalingB

signal pipes_emerged(real_pipe_index: int, decoy_indices: Array)
signal decoy_hit(pipe_index: int)
signal fireball_breathed(origin: Vector2, vel: Vector2)
signal shell_spin_started(dir: int)

const PIPE_COUNT: int = 7
const POP_INTERVAL: float = 1.6
const EXPOSE_DURATION: float = 1.4
const SHELL_SPIN_SPEED: float = 210.0
const HIGH_JUMP_VEL: float = -310.0

@export var archetype: String = "pipe_decoy" # 'pipe_decoy' (Lemmy/Wendy) or 'fire_spinner' (Ludwig)

var pipe_phase: String = "hidden" # 'hidden', 'exposed'
var active_real_pipe: int = 0
var active_decoys: Array[int] = []
var ludwig_state: String = "breathe" # 'breathe', 'shell_spin', 'high_jump'

var _state_timer: float = 0.0
var _cycle_index: int = 0

func _ready() -> void:
	boss_name = "Lemmy/Wendy" if archetype == "pipe_decoy" else "Ludwig"
	base_hp = 3
	super()
	_build_visual()

func _build_visual() -> void:
	var body := ColorRect.new()
	body.name = "KoopalingBody"
	body.size = Vector2(16.0, 20.0)
	body.position = Vector2(-8.0, -20.0)
	body.color = Color(0.95, 0.85, 0.2) if archetype == "pipe_decoy" else Color(0.25, 0.4, 0.9)
	add_child(body)

func hit_pipe_slot(pipe_index: int, by_peer_id: int = 1) -> Dictionary:
	if archetype == "pipe_decoy" and pipe_phase == "exposed":
		if pipe_index == active_real_pipe:
			pipe_phase = "hidden"
			_state_timer = POP_INTERVAL
			return apply_hit("stomp", by_peer_id)
		elif active_decoys.has(pipe_index):
			decoy_hit.emit(pipe_index)
			return {"result": "decoy", "points": 0, "is_1up": false}
	return {"result": "miss", "points": 0, "is_1up": false}

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	if is_defeated:
		return {"result": "ignored", "points": 0, "is_1up": false}
	if archetype == "fire_spinner":
		if ludwig_state == "shell_spin" and source == "stomp":
			return {"result": "blocked", "points": 0, "is_1up": false}
		var res: Dictionary = super.apply_hit(source, by_peer_id, combo_index)
		if String(res["result"]) == "damaged":
			ludwig_state = "shell_spin"
			_state_timer = 1.2
		return res
	return super.apply_hit(source, by_peer_id, combo_index)

func step_koopaling_b(delta: float, players: Array = []) -> void:
	if is_defeated or not is_active:
		return
	step_boss_timers(delta)
	_state_timer -= delta
	if archetype == "pipe_decoy":
		_step_pipe_decoy()
	else:
		_step_fire_spinner(delta)

func _step_pipe_decoy() -> void:
	match pipe_phase:
		"hidden":
			if _state_timer <= 0.0:
				active_real_pipe = _cycle_index % PIPE_COUNT
				var decoys_a: int = (active_real_pipe + 2) % PIPE_COUNT
				var decoys_b: int = (active_real_pipe + 4) % PIPE_COUNT
				active_decoys = [decoys_a, decoys_b]
				_cycle_index += 1
				pipe_phase = "exposed"
				_state_timer = EXPOSE_DURATION
				pipes_emerged.emit(active_real_pipe, active_decoys)
		"exposed":
			if _state_timer <= 0.0:
				pipe_phase = "hidden"
				_state_timer = POP_INTERVAL

func _step_fire_spinner(delta: float) -> void:
	match ludwig_state:
		"breathe":
			if _state_timer <= 0.0:
				fireball_breathed.emit(global_position, Vector2(float(facing) * 180.0, 0.0))
				ludwig_state = "shell_spin"
				_state_timer = 1.2
				shell_spin_started.emit(facing)
		"shell_spin":
			global_position.x += float(facing) * SHELL_SPIN_SPEED * delta
			if _state_timer <= 0.0:
				ludwig_state = "high_jump"
				velocity.y = HIGH_JUMP_VEL
				_state_timer = 0.9
		"high_jump":
			global_position.y += velocity.y * delta
			velocity.y += GRAVITY * delta
			if _state_timer <= 0.0:
				ludwig_state = "breathe"
				velocity = Vector2.ZERO
				_state_timer = 1.0
				facing = -facing