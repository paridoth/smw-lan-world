extends StaticBody2D
class_name SpecialBlock

## M27 — Classic SMW special blocks: multi-coin block (limited coin hits
## within a time window), invisible block (hidden solid until bumped from
## below, then spent), and vine block (spawns a ClimbableZone 'vine').

signal coin_dispensed(peer_id: int, remaining: int)
signal revealed(peer_id: int)
signal vine_grown(vine_node: Node)

const MULTI_COIN_DURATION: float = 4.0
const MULTI_COIN_MAX: int = 10
const VINE_MAX_HEIGHT: float = 128.0

@export var block_type: String = "multi_coin"  # 'multi_coin', 'invisible', 'vine'
var is_depleted: bool = false
var is_revealed: bool = true
var coins_dispensed: int = 0
var _multi_timer: float = 0.0
var _multi_started: bool = false
var spawned_vine: Node = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(16.0, 16.0)
	shape.shape = rect
	add_child(shape)

	if block_type == "invisible":
		is_revealed = false
		visible = false
		collision_layer = 0  # solidifies ONLY when hit from below
	else:
		collision_layer = 1  # Layer 1: World

	_build_visuals()

func _build_visuals() -> void:
	if block_type == "invisible":
		return  # invisible blocks have no resting visual
	var body := ColorRect.new()
	body.name = "SpecialBlockVisual"
	body.position = Vector2(-8.0, -8.0)
	body.size = Vector2(16.0, 16.0)
	if block_type == "vine":
		body.color = Color("#38a838")
	else:
		body.color = Color("#f8d838")
	add_child(body)

	var outline := ColorRect.new()
	outline.color = Color("#785800")
	outline.position = Vector2(-8.0, 6.0)
	outline.size = Vector2(16.0, 2.0)
	body.add_child(outline)

# ------------------------------------------------------------------ public API

## Bumps the block on behalf of peer_id. Returns true when the hit yields a result.
func hit_from_below(peer_id: int, network_manager: Node = null) -> bool:
	if is_depleted:
		return false

	if block_type == "invisible":
		is_revealed = true
		visible = true
		collision_layer = 1
		is_depleted = true
		revealed.emit(peer_id)
		if network_manager != null and network_manager.has_method("add_coin_for_player"):
			network_manager.add_coin_for_player(peer_id, 1)
		return true

	if block_type == "multi_coin":
		if not _multi_started:
			_multi_started = true
			_multi_timer = MULTI_COIN_DURATION
		coins_dispensed += 1
		if network_manager != null and network_manager.has_method("add_coin_for_player"):
			network_manager.add_coin_for_player(peer_id, 1)
		var rem: int = maxi(0, MULTI_COIN_MAX - coins_dispensed)
		coin_dispensed.emit(peer_id, rem)
		if coins_dispensed >= MULTI_COIN_MAX or _multi_timer <= 0.0:
			is_depleted = true
		return true

	if block_type == "vine":
		is_depleted = true
		var zone: Area2D = (load("res://scripts/world/climbable_zone.gd") as GDScript).new()
		zone.zone_type = "vine"
		zone.zone_size = Vector2(16.0, VINE_MAX_HEIGHT)
		zone.position = global_position + Vector2(0.0, -VINE_MAX_HEIGHT * 0.5 - 8.0)
		get_parent().add_child(zone)
		spawned_vine = zone
		vine_grown.emit(spawned_vine)
		return true

	return false

func step_block(delta: float) -> void:
	if block_type == "multi_coin" and _multi_started and not is_depleted:
		_multi_timer -= delta
		if _multi_timer <= 0.0:
			is_depleted = true

# ------------------------------------------------------------------ frame hook

func _physics_process(_delta: float) -> void:
	step_block(_delta)