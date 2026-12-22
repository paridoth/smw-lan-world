extends "res://scripts/bosses/boss_base.gd"
class_name KoopalingA

signal knocked_into_lava(by_peer_id: int)
signal ground_slam_stun(stun_duration: float)
signal magic_ball_fired(origin: Vector2, vel: Vector2)

const TILT_MAX_ANGLE: float = deg_to_rad(20.0)
const TILT_FREQ: float = 1.4
const KNOCKBACK_IMPULSE_X: float = 95.0
const PLATFORM_HALF_WIDTH: float = 110.0
const CLIMB_SPEED: float = 95.0
const CEILING_DROP_SPEED: float = 340.0
const SLAM_STUN_DURATION: float = 0.75
const WALK_SPEED: float = 85.0
const FIRE_INTERVAL: float = 1.8

@export var archetype: String = "tilter" # 'tilter' or 'climber'

var platform_center_x: float = 240.0
var platform_tilt_rad: float = 0.0
var arena_left_x: float = 64.0
var arena_right_x: float = 416.0
var ceiling_y: float = 64.0
var floor_y: float = 288.0
var climber_state: String = "walk" # 'walk', 'climb_wall', 'ceiling_stalk', 'drop_slam'

var _elapsed: float = 0.0
var _shot_timer: float = 1.8

func _ready() -> void:
	boss_name = "Iggy/Larry" if archetype == "tilter" else "Morton/Roy"
	base_hp = 3
	super()
	_build_visual()

func _build_visual() -> void:
	var body := ColorRect.new()
	body.name = "KoopalingBody"
	body.size = Vector2(16.0, 20.0)
	body.position = Vector2(-8.0, -20.0)
	body.color = Color(0.3, 0.75, 0.35) if archetype == "tilter" else Color(0.55, 0.3, 0.8)
	add_child(body)

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	if is_defeated:
		return {"result": "ignored", "points": 0, "is_1up": false}
	if archetype == "tilter":
		if not can_be_hurt_by(source):
			return {"result": "blocked", "points": 0, "is_1up": false}
		global_position.x += KNOCKBACK_IMPULSE_X * float(facing)
		if absf(global_position.x - platform_center_x) > PLATFORM_HALF_WIDTH:
			is_defeated = true
			visible = false
			set_deferred("collision_layer", 0)
			knocked_into_lava.emit(by_peer_id)
			boss_defeated.emit(boss_name, by_peer_id)
			return {"result": "defeated", "points": 1000, "is_1up": false}
		return {"result": "pushed", "points": 0, "is_1up": false}
	return super.apply_hit(source, by_peer_id, combo_index)

func step_koopaling(delta: float, players: Array = []) -> void:
	if is_defeated or not is_active:
		return
	step_boss_timers(delta)
	_elapsed += delta
	if archetype == "tilter":
		_step_tilter(delta)
	else:
		_step_climber(delta, players)

func _step_tilter(delta: float) -> void:
	platform_tilt_rad = sin(_elapsed * TILT_FREQ) * TILT_MAX_ANGLE
	global_position.x += sin(platform_tilt_rad) * 45.0 * delta
	_shot_timer -= delta
	if _shot_timer <= 0.0:
		_shot_timer += FIRE_INTERVAL
		magic_ball_fired.emit(global_position, Vector2(float(facing) * 150.0, -40.0))

func _step_climber(delta: float, players: Array) -> void:
	match climber_state:
		"walk":
			global_position.x += WALK_SPEED * float(facing) * delta
			if global_position.x >= arena_right_x or global_position.x <= arena_left_x:
				climber_state = "climb_wall"
		"climb_wall":
			global_position.y -= CLIMB_SPEED * delta
			if global_position.y <= ceiling_y:
				global_position.y = ceiling_y
				climber_state = "ceiling_stalk"
		"ceiling_stalk":
			var target_x: float = _nearest_player_x(players)
			if not is_zero_approx(target_x - global_position.x):
				var step: float = minf(WALK_SPEED * delta, absf(target_x - global_position.x))
				global_position.x += signf(target_x - global_position.x) * step
				if absf(target_x - global_position.x) <= 16.0:
					climber_state = "drop_slam"
		"drop_slam":
			global_position.y += CEILING_DROP_SPEED * delta
			if global_position.y >= floor_y:
				global_position.y = floor_y
				ground_slam_stun.emit(SLAM_STUN_DURATION)
				facing = -facing
				climber_state = "walk"

func _nearest_player_x(players: Array) -> float:
	var best_x: float = NAN
	var best_dist: float = INF
	for p in players:
		if p == null:
			continue
		var dead_flag: Variant = (p as Dictionary).get("is_dead") if p is Dictionary else null
		if dead_flag != null and bool(dead_flag):
			continue
		var pg: Variant = (p as Dictionary).get("global_position") if p is Dictionary else (p.get("global_position") as Variant)
		if typeof(pg) != TYPE_VECTOR2:
			continue
		var d: float = absf((pg as Vector2).x - global_position.x)
		if d < best_dist:
			best_dist = d
			best_x = (pg as Vector2).x
	return best_x