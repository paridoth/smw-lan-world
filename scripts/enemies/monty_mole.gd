extends "res://scripts/enemies/enemy_base.gd"
class_name MontyMole

## M40 — Monty Mole: waits buried underground (no collision layer),
## then bursts out of the ground and chases the nearest player when
## one wanders within TRIGGER_DIST.

signal emerged()

const TRIGGER_DIST: float = 120.0
const HOP_OUT_VEL: float = -190.0
const CHASE_SPEED: float = 78.0

var state: String = "burrowed"   # 'burrowed' | 'chasing'

func _ready() -> void:
	enemy_type = "monty_mole"
	super()
	if state == "burrowed":
		collision_layer = 0
	# Brown mole body.
	var body := ColorRect.new()
	body.color = Color("#8a5a2b")
	body.custom_minimum_size = Vector2(14.0, 16.0)
	body.size = Vector2(14.0, 16.0)
	body.position = Vector2(-7.0, -16.0)
	add_child(body)

func _pick_target(players: Array) -> Variant:
	var best: Variant = null
	var best_dist: float = INF
	for p in players:
		if p == null:
			continue
		var dead_flag: Variant = p.get("is_dead")
		if dead_flag != null and bool(dead_flag):
			continue
		var pg: Variant = p.get("global_position")
		if typeof(pg) != TYPE_VECTOR2:
			continue
		var dist: float = global_position.distance_to(pg as Vector2)
		if dist < best_dist:
			best_dist = dist
			best = p
	return best

func step_mole(delta: float, players: Array = []) -> void:
	if is_defeated or not is_active:
		return
	if state == "burrowed":
		for p in players:
			if p == null:
				continue
			var dead_flag: Variant = p.get("is_dead")
			if dead_flag != null and bool(dead_flag):
				continue
			var pg: Variant = p.get("global_position")
			if typeof(pg) != TYPE_VECTOR2:
				continue
			if global_position.distance_to(pg as Vector2) <= TRIGGER_DIST:
				state = "chasing"
				collision_layer = 8
				velocity.y = HOP_OUT_VEL
				facing = 1 if (pg as Vector2).x >= global_position.x else -1
				emerged.emit()
				return
	else:
		var target: Variant = _pick_target(players)
		if target != null:
			var tp: Vector2 = target.global_position
			facing = 1 if tp.x >= global_position.x else -1
		velocity.x = CHASE_SPEED * float(facing)
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
	move_and_slide()