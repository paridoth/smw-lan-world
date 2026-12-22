extends "res://scripts/bosses/boss_base.gd"
class_name ClownCarBoss

## M50 — SMW Final Boss. King Koopa rides his iconic Clown Car in a 3-phase fight:
## players must stomp the dropping Mechakoopas and toss them UPWARD into the car.
## Phase 1: figure-8 hover + Mechakoopa drops. Phase 2: fire-rain intermission,
## bowling balls + Mechakoopas. Phase 3: angry red, aggressive bouncing + drops.

const HITS_PER_PHASE: int = 2
const DROP_INTERVAL: float = 2.4
const HOVER_AMP_X: float = 120.0
const HOVER_AMP_Y: float = 32.0
const HOVER_SPEED: float = 1.6
const PHASE3_HOVER_MULT: float = 2.2
const PHASE3_CHASE_SPEED: float = 46.0

signal mechakoopa_dropped(spawn_pos: Vector2)
signal fire_rain_started(count: int)
signal bowling_ball_dropped(spawn_pos: Vector2)
signal lan_credits_triggered(winning_peers: Array)

@export var stage_id: String = "final_castle"

var phase: int = 1 # 1, 2, 3
var phase_hits: int = 0 # 0..HITS_PER_PHASE-1 within current phase
var hover_center: Vector2 = Vector2(240.0, 120.0)

var _elapsed: float = 0.0
var _drop_timer: float = DROP_INTERVAL
var is_fire_raining: bool = false
var _fire_rain_timer: float = 0.0

var _car_visual: ColorRect

func _ready() -> void:
	boss_name = "King Koopa Clown Car"
	base_hp = HITS_PER_PHASE * 3 # always 3 phases x 2 Mechakoopa hits
	hp_per_extra_player = 0
	can_stomp = false
	fire_immune = true
	cape_immune = true
	super()
	_build_car_visual()

func _build_car_visual() -> void:
	# Iconic green/white smiling Clown Car (clean-room, ColorRect only).
	_car_visual = ColorRect.new()
	_car_visual.name = "ClownCarVisual"
	_car_visual.color = Color(0.15, 0.65, 0.2) # classic green shell-green body
	_car_visual.size = Vector2(40.0, 26.0)
	_car_visual.position = -_car_visual.size * 0.5 + Vector2(0.0, -34.0)
	add_child(_car_visual)

	var face := ColorRect.new()
	face.name = "ClownFace"
	face.color = Color(0.95, 0.92, 0.85) # white smiling face
	face.size = Vector2(24.0, 16.0)
	face.position = Vector2(-face.size.x * 0.5, -16.0)
	_car_visual.add_child(face)

	var mouth := ColorRect.new()
	mouth.name = "Smile"
	mouth.color = Color(0.3, 0.1, 0.1) # cheerful grin
	mouth.size = Vector2(14.0, 4.0)
	mouth.position = Vector2(-mouth.size.x * 0.5, -6.0)
	face.add_child(mouth)

func _tint_for_phase() -> void:
	if _car_visual == null:
		return
	if phase >= 3:
		_car_visual.color = Color(0.78, 0.12, 0.12) # angry red!
	else:
		_car_visual.color = Color(0.15, 0.65, 0.2)

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	# Only a Mechakoopa stomped and tossed UPWARD into the car can hurt it.
	if source != "mechakoopa":
		return {"result": "blocked", "points": 0, "is_1up": false}
	if is_fire_raining or boss_invuln_timer > 0.0:
		return {"result": "invuln", "points": 0, "is_1up": false}
	var res: Dictionary = super.apply_hit("shell", by_peer_id, combo_index)
	match String(res.get("result", "")):
		"damaged":
			phase_hits += 1
			if phase_hits >= HITS_PER_PHASE and phase < 3:
				phase += 1
				current_phase = phase
				phase_hits = 0
				is_fire_raining = true
				_fire_rain_timer = 1.5
				boss_phase_changed.emit(phase)
				fire_rain_started.emit(6)
			_tint_for_phase()
		"defeated":
			var ws: Node = get_node_or_null("/root/WorldState")
			if ws != null and ws.has_method("unlock_exit"):
				ws.call("unlock_exit", stage_id, "normal", by_peer_id)
			lan_credits_triggered.emit([by_peer_id])
	return res

func _chase_players(delta: float, players: Array) -> void:
	if phase < 3 or players.is_empty():
		return
	var best_dist: float = INF
	var target: Vector2 = hover_center
	var found: bool = false
	for p in players:
		if not (p is Node2D):
			continue
		var dead_flag: Variant = (p as Node).get("is_dead")
		if dead_flag != null and bool(dead_flag):
			continue
		var dist: float = hover_center.distance_to((p as Node2D).global_position)
		if dist < best_dist:
			best_dist = dist
			target = (p as Node2D).global_position
			found = true
	if found:
		hover_center = hover_center.move_toward(target, PHASE3_CHASE_SPEED * delta)

func step_clown_car(delta: float, players: Array = []) -> void:
	if is_defeated or not is_active:
		return
	step_boss_timers(delta)
	_elapsed += delta
	if is_fire_raining:
		_fire_rain_timer -= delta
		if _fire_rain_timer <= 0.0:
			is_fire_raining = false
		return
	var speed_mult: float = PHASE3_HOVER_MULT if phase >= 3 else 1.0
	var t: float = _elapsed * HOVER_SPEED * speed_mult
	# Figure-8 hover (Lissajous x=sin(t), y=sin(2t)).
	global_position = hover_center + Vector2(sin(t) * HOVER_AMP_X, sin(t * 2.0) * HOVER_AMP_Y)
	_chase_players(delta, players)
	_drop_timer -= delta
	if _drop_timer <= 0.0:
		_drop_timer = DROP_INTERVAL
		mechakoopa_dropped.emit(global_position + Vector2(0.0, 24.0))
		if phase == 2:
			bowling_ball_dropped.emit(global_position + Vector2(0.0, 28.0))