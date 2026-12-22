extends "res://scripts/enemies/enemy_base.gd"
class_name CharginChuck

## M40 — Chargin' Chuck: the classic SMW 3-HP football Koopa.
## 'charging' runs at players, 'clapping' hops toward them, and
## 'pitchin' lobs baseballs. Non-stomp hits (fire/cape/etc.) stun it
## briefly instead of flipping it; a star defeats it instantly.

signal projectile_thrown(kind: String, vel: Vector2)
signal hurt_stunned(remaining_hp: int)

const CHARGE_SPEED: float = 115.0
const CLAP_JUMP_VEL: float = -240.0
const THROW_INTERVAL: float = 1.6
const STUN_TIME: float = 0.6

var variant: String = "charging"   # 'charging' | 'clapping' | 'pitchin'
var stun_timer: float = 0.0
var action_timer: float = 0.0

func _ready() -> void:
	enemy_type = "chuck_" + variant
	max_hp = 3
	yoshi_edible = false
	if variant == "pitchin":
		action_timer = THROW_INTERVAL
	elif variant == "clapping":
		action_timer = 1.2
	super()
	# Green Koopa body wearing a football helmet (white shell + yellow stripe).
	var body := ColorRect.new()
	body.color = Color("#3aa63a")
	body.custom_minimum_size = Vector2(14.0, 14.0)
	body.size = Vector2(14.0, 14.0)
	body.position = Vector2(-7.0, -14.0)
	add_child(body)
	var helmet := ColorRect.new()
	helmet.color = Color.WHITE
	helmet.custom_minimum_size = Vector2(16.0, 6.0)
	helmet.size = Vector2(16.0, 6.0)
	helmet.position = Vector2(-8.0, -20.0)
	add_child(helmet)
	var stripe := ColorRect.new()
	stripe.color = Color("#e0d03c")
	stripe.custom_minimum_size = Vector2(4.0, 6.0)
	stripe.size = Vector2(4.0, 6.0)
	stripe.position = Vector2(-2.0, -20.0)
	add_child(stripe)

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	if source == "star":
		# Classic SMW: a star KO's Chargin' Chuck in one hit.
		hp = 1
	var result: Dictionary = super.apply_hit(source, by_peer_id, combo_index)
	if str(result.get("result", "")) == "damaged":
		stun_timer = STUN_TIME
		hurt_stunned.emit(hp)
	return result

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

func step_chuck(delta: float, players: Array = []) -> void:
	if is_defeated or not is_active:
		return
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)
		velocity.x = 0.0
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
		move_and_slide()
		return
	var target: Variant = _pick_target(players)
	if target != null:
		var tp: Vector2 = target.global_position
		facing = 1 if tp.x >= global_position.x else -1
	match variant:
		"charging":
			velocity.x = CHARGE_SPEED * float(facing)
		"clapping":
			velocity.x = 0.0
			action_timer -= delta
			if action_timer <= 0.0 and is_on_floor():
				velocity.y = CLAP_JUMP_VEL
				action_timer = 1.2
		"pitchin":
			velocity.x = 0.0
			action_timer -= delta
			if action_timer <= 0.0:
				projectile_thrown.emit("baseball", Vector2(float(facing) * 180.0, 0.0))
				action_timer = THROW_INTERVAL
		_:
			pass
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
	move_and_slide()