extends CharacterBody2D
class_name EnemyBase

signal defeated(by_peer_id: int, source: String, points: int, is_1up: bool)
signal damaged(remaining_hp: int, source: String)
signal activated()

const COMBO_LADDER: Array[int] = [100, 200, 400, 800, 1000, 2000, 4000, 8000]
const DEFAULT_ACTIVATION_RADIUS: float = 420.0
const GRAVITY: float = 1350.0
const MAX_FALL: float = 270.0

@export var enemy_type: String = "generic"
@export var area_id: String = "hub_meadow"
@export var max_hp: int = 1
@export var activation_radius: float = DEFAULT_ACTIVATION_RADIUS

var hp: int = 1
var facing: int = -1
var is_defeated: bool = false
var is_active: bool = false
var spawn_origin: Vector2 = Vector2.ZERO
var can_stomp: bool = true
var can_spin_stomp: bool = true
var fire_immune: bool = false
var cape_immune: bool = false
var shell_immune: bool = false
var star_immune: bool = false
var yoshi_edible: bool = true

func _ready() -> void:
	collision_layer = 8
	collision_mask = 1 | 2
	hp = max_hp
	if spawn_origin == Vector2.ZERO:
		spawn_origin = global_position
	if get_node_or_null("CollisionShape2D") == null:
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(14.0, 14.0)
		shape.shape = rect
		shape.position = Vector2(0.0, -7.0)
		add_child(shape)

static func compute_combo_reward(combo_index: int) -> Dictionary:
	if combo_index >= COMBO_LADDER.size():
		return {"points": 0, "is_1up": true}
	return {"points": COMBO_LADDER[maxi(0, combo_index)], "is_1up": false}

func update_activation(players: Array) -> bool:
	if is_defeated:
		return false
	if is_active:
		return true
	for p in players:
		if p == null:
			continue
		var dead_flag: Variant = p.get("is_dead")
		if dead_flag != null and bool(dead_flag):
			continue
		var pg = p.get("global_position")
		if typeof(pg) != TYPE_VECTOR2:
			continue
		if global_position.distance_to(pg as Vector2) <= activation_radius:
			is_active = true
			activated.emit()
			return true
	return false

func can_be_hurt_by(source: String) -> bool:
	match source:
		"stomp":
			return can_stomp
		"spin_stomp":
			return can_spin_stomp
		"fire":
			return not fire_immune
		"cape":
			return not cape_immune
		"shell":
			return not shell_immune
		"slide":
			return true
		"star":
			return not star_immune
		"yoshi_stomp", "yoshi_eat":
			return yoshi_edible
		_:
			return false

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	if is_defeated:
		return {"result": "ignored", "points": 0, "is_1up": false}
	if not can_be_hurt_by(source):
		return {"result": "blocked", "points": 0, "is_1up": false}
	hp -= 1
	if hp > 0:
		damaged.emit(hp, source)
		return {"result": "damaged", "points": 0, "is_1up": false}
	is_defeated = true
	visible = false
	set_deferred("collision_layer", 0)
	var reward: Dictionary = compute_combo_reward(combo_index)
	defeated.emit(by_peer_id, source, int(reward["points"]), bool(reward["is_1up"]))
	return {"result": "defeated", "points": int(reward["points"]), "is_1up": bool(reward["is_1up"])}

func reset_enemy() -> void:
	hp = max_hp
	is_defeated = false
	is_active = false
	visible = true
	collision_layer = 8
	global_position = spawn_origin
	velocity = Vector2.ZERO