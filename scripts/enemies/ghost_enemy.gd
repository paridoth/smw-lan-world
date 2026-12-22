extends "res://scripts/enemies/enemy_base.gd"
class_name GhostEnemy

## M42 — Ghost House enemies: Boo, Big Boo, Eerie, Boo Ring.
## Boos cover their faces (shy) when any player looks at them; multi-player gaze check!

signal shy_state_changed(is_shy: bool)

const BOO_CHASE_SPEED: float = 54.0
const BIG_BOO_CHASE_SPEED: float = 36.0
const EERIE_SPEED: float = 64.0
const RING_RADIUS: float = 64.0
const RING_ANGULAR_SPEED: float = 1.6
const GAZE_RANGE: float = 320.0

var variant: String = "boo"  # 'boo', 'big_boo', 'eerie', 'boo_ring'
var is_shy: bool = false
var ring_center: Vector2 = Vector2.ZERO
var ring_angle: float = 0.0
var _eerie_time: float = 0.0

func _ready() -> void:
	enemy_type = "ghost_" + variant
	# Ghosts are immune to normal attacks — only Star power defeats them!
	can_stomp = false
	fire_immune = true
	cape_immune = true
	shell_immune = true
	yoshi_edible = false
	star_immune = false  # Star bounces DO defeat ghosts (SMW-style)
	can_spin_stomp = true  # SMW spin jump still bounces off safely!
	super()
	var body_size := Vector2(14.0, 14.0)
	if variant == "big_boo":
		body_size = Vector2(36.0, 36.0)
	var body := ColorRect.new()
	body.color = Color("#f8f8ff")  # crisp ghostly white
	body.custom_minimum_size = body_size
	body.size = body_size
	body.position = -Vector2(body_size.x * 0.5, body_size.y)
	add_child(body)
	if is_shy or variant == "boo" or variant == "big_boo":
		var blush_l := ColorRect.new()
		blush_l.color = Color("#ff9db4")
		blush_l.custom_minimum_size = Vector2(3.0, 2.0)
		blush_l.size = Vector2(3.0, 2.0)
		blush_l.position = Vector2(-body_size.x * 0.35, -body_size.y * 0.55)
		blush_l.visible = is_shy
		add_child(blush_l)
		var blush_r := ColorRect.new()
		blush_r.color = Color("#ff9db4")
		blush_r.custom_minimum_size = Vector2(3.0, 2.0)
		blush_r.size = Vector2(3.0, 2.0)
		blush_r.position = Vector2(body_size.x * 0.35 - 3.0, -body_size.y * 0.55)
		blush_r.visible = is_shy
		add_child(blush_r)

func is_watched_by_any_player(players: Array) -> bool:
	## Multi-player gaze check: true if ANY living player within GAZE_RANGE faces the ghost.
	for p in players:
		if p == null or not (p is Node):
			continue
		var dead_flag: Variant = (p as Node).get("is_dead")
		if dead_flag != null and bool(dead_flag):
			continue
		var pv: Variant = (p as Node).get("global_position")
		if typeof(pv) != TYPE_VECTOR2:
			continue
		var p_facing: Variant = (p as Node).get("facing")
		if typeof(p_facing) != TYPE_INT:
			continue
		if global_position.distance_to(pv as Vector2) > GAZE_RANGE:
			continue
		var facing := int(p_facing)
		if facing == 1 and global_position.x > (pv as Vector2).x:
			return true
		if facing == -1 and global_position.x < (pv as Vector2).x:
			return true
	return false

func _nearest_living_player(players: Array) -> Node2D:
	var best: Node2D = null
	var best_dist: float = INF
	for p in players:
		if p == null or not (p is Node):
			continue
		var dead_flag: Variant = (p as Node).get("is_dead")
		if dead_flag != null and bool(dead_flag):
			continue
		var pv: Variant = (p as Node).get("global_position")
		if typeof(pv) != TYPE_VECTOR2:
			continue
		var d: float = global_position.distance_to(pv as Vector2)
		if best == null or d < best_dist:
			best = p as Node2D
			best_dist = d
	return best

func step_ghost(delta: float, players: Array = []) -> void:
	if is_defeated or not is_active:
		return
	match variant:
		"boo", "big_boo":
			var watched: bool = is_watched_by_any_player(players)
			if watched != is_shy:
				is_shy = watched
				shy_state_changed.emit(is_shy)
			if is_shy:
				velocity = Vector2.ZERO  # frozen & blushing!
				return
			var target: Node2D = _nearest_living_player(players)
			if target != null:
				var speed := BOO_CHASE_SPEED if variant == "boo" else BIG_BOO_CHASE_SPEED
				velocity = (target.global_position - global_position).normalized() * speed
				global_position += velocity * delta
		"eerie":
			_eerie_time += delta
			velocity = Vector2(EERIE_SPEED * float(facing), cos(_eerie_time * 3.0) * 40.0)
			global_position += velocity * delta
		"boo_ring":
			ring_angle += RING_ANGULAR_SPEED * delta
			global_position = ring_center + Vector2(cos(ring_angle), sin(ring_angle)) * RING_RADIUS
		_:
			pass