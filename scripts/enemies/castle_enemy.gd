extends "res://scripts/enemies/enemy_base.gd"
class_name CastleEnemy

## M43 — Castle & Fortress enemies: Thwomp, Dry Bones, Bony Beetle.
## 'thwomp': ceiling stone block; slams down when a player passes below.
## 'dry_bones': skeleton that crumbles under stomps and reforms after a delay.
## 'bony_beetle': walks with a spike ring that periodically pops out;
## stomping it while spiked hurts the player (blocked hit).

signal slammed_ground()
signal crumbled()
signal reformed()

const THWOMP_SLAM_SPEED: float = 320.0
const THWOMP_RISE_SPEED: float = 55.0
const THWOMP_TRIGGER_X: float = 48.0
const DRY_BONES_REFORM_TIME: float = 3.5
const BONY_SPIKE_CYCLE: float = 2.0
const WALK_SPEED: float = 44.0

var variant: String = "thwomp"   # 'thwomp' | 'dry_bones' | 'bony_beetle'
var state: String = "idle"       # thwomp: idle/slamming/resting/rising; dry_bones: walking/crumbled
var state_timer: float = 0.0
var spikes_out: bool = false     # for bony_beetle
var home_y: float = 0.0

func _ready() -> void:
	enemy_type = "castle_" + variant
	if variant == "thwomp":
		can_stomp = false
		fire_immune = true
		cape_immune = true
		shell_immune = true
		yoshi_edible = false
	elif variant == "dry_bones":
		fire_immune = true
		yoshi_edible = false
	elif variant == "bony_beetle":
		fire_immune = true
		yoshi_edible = false
	super()
	if home_y == 0.0:
		home_y = global_position.y
	var body := ColorRect.new()
	match variant:
		"thwomp":
			body.color = Color("#8a8a92")
			body.custom_minimum_size = Vector2(16.0, 16.0)
			body.size = Vector2(16.0, 16.0)
			body.position = Vector2(-8.0, -16.0)
		"dry_bones":
			body.color = Color("#e8e4d0")
			body.custom_minimum_size = Vector2(14.0, 14.0)
			body.size = Vector2(14.0, 14.0)
			body.position = Vector2(-7.0, -14.0)
		_:
			body.color = Color("#f0ead6")
			body.custom_minimum_size = Vector2(14.0, 12.0)
			body.size = Vector2(14.0, 12.0)
			body.position = Vector2(-7.0, -12.0)
	add_child(body)

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	if variant == "dry_bones" and (source == "stomp" or source == "spin_stomp") \
			and not is_defeated and can_be_hurt_by(source):
		state = "crumbled"
		state_timer = DRY_BONES_REFORM_TIME
		collision_layer = 0
		crumbled.emit()
		return {"result": "crumbled", "points": 100, "is_1up": false}
	if variant == "bony_beetle" and spikes_out and source == "stomp":
		return {"result": "blocked", "points": 0, "is_1up": false}
	return super.apply_hit(source, by_peer_id, combo_index)

func step_castle_enemy(delta: float, players: Array = []) -> void:
	if is_defeated or not is_active:
		return
	match variant:
		"thwomp":
			_step_thwomp(delta, players)
		"dry_bones":
			_step_dry_bones(delta)
		_:
			_step_bony_beetle(delta)

func _step_thwomp(delta: float, players: Array) -> void:
	match state:
		"idle":
			for p in players:
				if p == null:
					continue
				var dead_flag: Variant = p.get("is_dead")
				if dead_flag != null and bool(dead_flag):
					continue
				var pg = p.get("global_position")
				if typeof(pg) != TYPE_VECTOR2:
					continue
				var pos := pg as Vector2
				if absf(pos.x - global_position.x) <= THWOMP_TRIGGER_X \
						and pos.y > global_position.y:
					state = "slamming"
					break
		"slamming":
			velocity = Vector2(0.0, THWOMP_SLAM_SPEED)
			move_and_slide()
			if is_on_floor():
				state = "resting"
				state_timer = 0.8
				velocity = Vector2.ZERO
				slammed_ground.emit()
		"resting":
			state_timer -= delta
			if state_timer <= 0.0:
				state = "rising"
		"rising":
			global_position.y = maxf(home_y, global_position.y - THWOMP_RISE_SPEED * delta)
			if global_position.y <= home_y:
				state = "idle"

func _step_dry_bones(delta: float) -> void:
	match state:
		"crumbled":
			state_timer -= delta
			if state_timer <= 0.0:
				state = "walking"
				collision_layer = 8
				reformed.emit()
		"walking":
			velocity.x = WALK_SPEED * float(facing)
			velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
			move_and_slide()
			if is_on_wall():
				facing = -facing

func _step_bony_beetle(delta: float) -> void:
	state_timer += delta
	if state_timer >= BONY_SPIKE_CYCLE:
		state_timer = 0.0
		spikes_out = not spikes_out
	if not spikes_out:
		velocity.x = WALK_SPEED * float(facing)
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
		move_and_slide()
		if is_on_wall():
			facing = -facing