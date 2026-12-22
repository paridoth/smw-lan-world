extends CharacterBody2D
class_name Fireball

## M21 — Fire Flower projectile: bouncing SMW fireball with a short lifetime,
## wall expiry, and enemy-hit resolution (host-authoritative defeat hook).

signal hit_enemy(enemy: Node, owner_peer_id: int)
signal expired()

const SPEED_X: float = 240.0
const BOUNCE_VEL_Y: float = -165.0
const GRAVITY: float = 1100.0
const MAX_LIFETIME: float = 2.5
const MAX_FALL_SPEED: float = 260.0

var owner_peer_id: int = 1
var facing: int = 1
var is_active: bool = true
var lifetime: float = 0.0

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 0    # fireballs are ghosts to other bodies
	collision_mask = 1 | 2 # World + OneWay (so floors/walls still stop them)

	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(6.0, 6.0)
	shape.shape = rect
	shape.position = Vector2(0.0, -3.0)  # origin at the feet
	add_child(shape)

	var visual := ColorRect.new()
	visual.name = "Visual"
	visual.position = Vector2(-3.0, -6.0)
	visual.size = Vector2(6.0, 6.0)
	visual.color = Color("#f8a030")
	add_child(visual)

	var core := ColorRect.new()
	core.name = "Core"
	core.position = Vector2(-1.5, -4.5)
	core.size = Vector2(3.0, 3.0)
	core.color = Color("#f8e878")
	add_child(core)

	# Enemy-contact sensor (layer 0 so only this script's logic sees bodies;
	# mask 4th bit = Layer 4: Enemy).
	var hit_area := Area2D.new()
	hit_area.name = "HitArea"
	hit_area.collision_layer = 0
	hit_area.collision_mask = 8  # Layer 4 (bit 8): Enemy
	var area_shape := CollisionShape2D.new()
	var area_rect := RectangleShape2D.new()
	area_rect.size = Vector2(10.0, 10.0)
	area_shape.shape = area_rect
	area_shape.position = Vector2(0.0, -4.0)
	hit_area.add_child(area_shape)
	hit_area.body_entered.connect(_on_hit_body_entered)
	add_child(hit_area)

func _on_hit_body_entered(body: Node2D) -> void:
	resolve_enemy_hit(body)

# ------------------------------------------------------------------ public API

## Deterministic per-frame fireball flight. Driven externally (tests / spawner).
func step_fireball(delta: float) -> void:
	if not is_active:
		return
	lifetime += delta
	if lifetime >= MAX_LIFETIME:
		_expire()
		return
	velocity.x = SPEED_X * float(facing)
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL_SPEED)
	move_and_slide()
	if is_on_wall():
		_expire()
		return
	if is_on_floor():
		velocity.y = BOUNCE_VEL_Y

## Resolves an enemy contact: defeats a living enemy and retires the fireball.
## Returns true when this call performed the defeat.
func resolve_enemy_hit(enemy: Node) -> bool:
	if not is_active or enemy == null or bool(enemy.get("is_defeated")):
		return false
	enemy.set("is_defeated", true)
	enemy.visible = false
	if enemy.has_signal("defeated"):
		enemy.defeated.emit(owner_peer_id, false)
	hit_enemy.emit(enemy, owner_peer_id)
	_expire()
	return true

func _expire() -> void:
	if not is_active:
		return
	is_active = false
	visible = false
	expired.emit()
	if get_parent() != null:
		call_deferred("queue_free")