extends CharacterBody2D
class_name PowerupPickup

## M21 — Portable power-up pickups (Super Mushroom, Fire Flower, Cape Feather,
## Starman). Retro clean-room visuals per item; player sensor collects on touch.
## Movement is driven externally via step_powerup(delta) (tests / spawners),
## keeping behaviour deterministic and frame-controllable.

signal collected(peer_id: int, item_id: String)

const MUSHROOM_SPEED: float = 55.0
const STAR_SPEED: float = 75.0
const STAR_BOUNCE_VEL: float = -220.0
const GRAVITY: float = 900.0

var item_id: String = "mushroom"   # 'mushroom' | 'fire_flower' | 'cape_feather' | 'starman'
var move_dir: int = 1              # horizontal travel direction (walking items)
var is_collected: bool = false

var _phase: float = 0.0            # cape-feather sway oscillator
var _pickup_area: Area2D = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 16  # Layer 5 (bit 16): Interactable
	collision_mask = 1 | 2  # World + OneWay

	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(14.0, 14.0)
	shape.shape = rect
	shape.position = Vector2(0.0, -7.0)  # origin at the feet
	add_child(shape)

	_build_visuals()

	# Player-touch sensor (layer 16 Interactable vs layer 4 Player).
	_pickup_area = Area2D.new()
	_pickup_area.name = "PickupArea"
	_pickup_area.collision_layer = 16
	_pickup_area.collision_mask = 4  # Layer 3 (bit 4): Player
	var area_shape := CollisionShape2D.new()
	var area_rect := RectangleShape2D.new()
	area_rect.size = Vector2(18.0, 18.0)
	area_shape.shape = area_rect
	area_shape.position = Vector2(0.0, -8.0)
	_pickup_area.add_child(area_shape)
	_pickup_area.body_entered.connect(_on_body_entered)
	add_child(_pickup_area)

func _on_body_entered(body: Node2D) -> void:
	collect_by_player(body)

# ------------------------------------------------------------------ public API

## Deterministic per-frame pickup behaviour, keyed on item_id.
func step_powerup(delta: float) -> void:
	match item_id:
		"mushroom":
			velocity.x = MUSHROOM_SPEED * float(move_dir)
			velocity.y += GRAVITY * delta
			move_and_slide()
			if is_on_wall():
				move_dir = -move_dir
		"fire_flower":
			# Stationary: gravity keeps it planted on the ground/block it spawns on.
			velocity.y += GRAVITY * delta
			move_and_slide()
		"cape_feather":
			# Gentle downward sway-float (no gravity, slow sine drift).
			_phase += delta
			velocity = Vector2(sin(_phase * 4.0) * 24.0, 42.0)
			move_and_slide()
		"starman":
			if not is_on_floor():
				velocity.y += GRAVITY * delta
			velocity.x = STAR_SPEED * float(move_dir)
			move_and_slide()
			if is_on_wall():
				move_dir = -move_dir
			if is_on_floor():
				velocity.y = STAR_BOUNCE_VEL

## Hands the pickup to a touching player. Returns true when this call performed
## the collection (false when already collected or player == null).
func collect_by_player(player: Node) -> bool:
	if is_collected or player == null:
		return false
	is_collected = true
	visible = false
	set_deferred("collision_layer", 0)
	if item_id == "starman":
		if player.has_method("activate_starman"):
			player.activate_starman()
	elif player.has_method("collect_powerup"):
		player.collect_powerup(item_id)
	collected.emit(int(player.get("peer_id")), item_id)
	return true

# ------------------------------------------------------------------ visuals

## Retro clean-room ColorRect art per item id (red-cap mushroom, orange/white
## fire flower, gold feather, bright yellow star).
func _build_visuals() -> void:
	var visuals := Node2D.new()
	visuals.name = "Visuals"
	add_child(visuals)
	match item_id:
		"fire_flower":
			_add_rect(visuals, "Petal", Vector2(-5.0, -13.0), Vector2(10.0, 6.0), Color("#f8a030"))
			_add_rect(visuals, "Core", Vector2(-3.0, -12.0), Vector2(6.0, 4.0), Color("#f8f8f8"))
			_add_rect(visuals, "Stem", Vector2(-1.5, -7.0), Vector2(3.0, 7.0), Color("#3c9a3c"))
		"cape_feather":
			_add_rect(visuals, "Quill", Vector2(-1.0, -12.0), Vector2(2.0, 12.0), Color("#c89818"))
			_add_rect(visuals, "Plume", Vector2(-4.0, -14.0), Vector2(8.0, 8.0), Color("#f7d51d"))
			_add_rect(visuals, "Tip", Vector2(-3.0, -16.0), Vector2(6.0, 3.0), Color("#f8e878"))
		"starman":
			_add_rect(visuals, "StarCore", Vector2(-5.0, -12.0), Vector2(10.0, 10.0), Color("#ffe838"))
			_add_rect(visuals, "StarArmL", Vector2(-7.0, -9.0), Vector2(2.0, 4.0), Color("#fff8a0"))
			_add_rect(visuals, "StarArmR", Vector2(5.0, -9.0), Vector2(2.0, 4.0), Color("#fff8a0"))
			_add_rect(visuals, "EyeL", Vector2(-3.0, -10.0), Vector2(2.0, 3.0), Color("#201818"))
			_add_rect(visuals, "EyeR", Vector2(1.0, -10.0), Vector2(2.0, 3.0), Color("#201818"))
		_:  # "mushroom" (default)
			_add_rect(visuals, "Cap", Vector2(-7.0, -14.0), Vector2(14.0, 7.0), Color("#e73b2f"))
			_add_rect(visuals, "CapSpot", Vector2(-3.0, -13.0), Vector2(6.0, 4.0), Color("#f8f8f8"))
			_add_rect(visuals, "Stem", Vector2(-4.0, -7.0), Vector2(8.0, 7.0), Color("#f8e0b0"))

func _add_rect(parent: Node, node_name: String, pos: Vector2, size: Vector2, color: Color) -> void:
	var rect := ColorRect.new()
	rect.name = node_name
	rect.position = pos
	rect.size = size
	rect.color = color
	parent.add_child(rect)