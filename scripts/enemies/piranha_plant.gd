extends "res://scripts/enemies/enemy_base.gd"
class_name PiranhaPlant

signal fireball_spat(target_dir: Vector2)

const EMERGE_HEIGHT: float = 28.0
const EMERGE_SPEED: float = 48.0
const JUMP_VEL_Y: float = -230.0
const JUMP_GRAVITY: float = 420.0
const WAIT_HIDDEN: float = 1.2
const WAIT_EXPOSED: float = 1.0
const PROXIMITY_PAUSE_X: float = 28.0   # Classic SMW: won't emerge when a player stands right on/beside the pipe!

@export var variant: String = "classic"  # 'classic', 'jumping', 'venus_fire'
var phase: String = "hidden"             # 'hidden', 'emerging', 'exposed', 'retracting', 'jumping_air'
var phase_timer: float = 0.0
var base_pos: Vector2 = Vector2.ZERO
var _fired_this_cycle: bool = false

func _ready() -> void:
	enemy_type = "piranha_" + variant
	can_stomp = false      # Normal stomp hurts the player!
	can_spin_stomp = true  # SMW spin jump bounces safely!
	super()
	if base_pos == Vector2.ZERO:
		base_pos = global_position
	var stem := ColorRect.new()
	stem.color = Color("#2c8c1c")
	stem.custom_minimum_size = Vector2(6.0, 24.0)
	stem.size = Vector2(6.0, 24.0)
	stem.position = Vector2(-3.0, -6.0)
	add_child(stem)
	var bulb := ColorRect.new()
	bulb.color = Color("#d82800")
	bulb.custom_minimum_size = Vector2(16.0, 14.0)
	bulb.size = Vector2(16.0, 14.0)
	bulb.position = Vector2(-8.0, -30.0)
	add_child(bulb)
	for i in range(2):
		var spot := ColorRect.new()
		spot.color = Color.WHITE
		spot.custom_minimum_size = Vector2(4.0, 4.0)
		spot.size = Vector2(4.0, 4.0)
		spot.position = Vector2(-6.0 + float(i) * 8.0, -27.0)
		add_child(spot)

func is_player_blocking_pipe(players: Array) -> bool:
	for p in players:
		if p == null:
			continue
		var dead_flag: Variant = p.get("is_dead")
		if dead_flag != null and bool(dead_flag):
			continue
		var pg = p.get("global_position")
		if typeof(pg) != TYPE_VECTOR2:
			continue
		var pos: Vector2 = pg
		if absf(pos.x - base_pos.x) <= PROXIMITY_PAUSE_X \
				and absf(pos.y - base_pos.y) <= 48.0:
			return true
	return false

func step_piranha(delta: float, players: Array = []) -> void:
	if is_defeated or not is_active:
		return
	match phase:
		"hidden":
			phase_timer -= delta
			if phase_timer <= 0.0 and not is_player_blocking_pipe(players):
				if variant == "jumping":
					phase = "jumping_air"
					velocity.y = JUMP_VEL_Y
					_fired_this_cycle = false
				else:
					phase = "emerging"
					_fired_this_cycle = false
		"emerging":
			global_position.y = maxf(base_pos.y - EMERGE_HEIGHT, \
					global_position.y - EMERGE_SPEED * delta)
			if global_position.y <= base_pos.y - EMERGE_HEIGHT:
				phase = "exposed"
				phase_timer = WAIT_EXPOSED
		"exposed":
			if variant == "venus_fire" and not _fired_this_cycle:
				_fired_this_cycle = true
				var dir: Vector2 = Vector2(-1.0, -0.3).normalized()
				var nearest_player: Node2D = null
				var best_dist: float = INF
				for p in players:
					if p == null or not p is Node2D:
						continue
					var dead_flag: Variant = p.get("is_dead")
					if dead_flag != null and bool(dead_flag):
						continue
					var d: float = global_position.distance_to((p as Node2D).global_position)
					if d < best_dist:
						best_dist = d
						nearest_player = p
				if nearest_player != null and best_dist > 0.0:
					dir = ((nearest_player as Node2D).global_position - global_position).normalized()
				fireball_spat.emit(dir)
			phase_timer -= delta
			if phase_timer <= 0.0:
				phase = "retracting"
		"retracting":
			global_position.y = minf(base_pos.y, \
					global_position.y + EMERGE_SPEED * delta)
			if global_position.y >= base_pos.y:
				phase = "hidden"
				phase_timer = WAIT_HIDDEN
		"jumping_air":
			velocity.y += JUMP_GRAVITY * delta
			global_position.y += velocity.y * delta
			if global_position.y >= base_pos.y:
				global_position.y = base_pos.y
				velocity.y = 0.0
				phase = "hidden"
				phase_timer = WAIT_HIDDEN