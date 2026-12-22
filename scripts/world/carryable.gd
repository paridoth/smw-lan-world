extends CharacterBody2D
class_name Carryable

## M15 — Unified carry, drop, kick & upward-throw system for portable items
## (Koopa shells, P-switches, keys, springboards, POW blocks).
## Node origin sits at the carrier's hand height; collision shape is offset
## so the visual body rests just above the feet. Shells slide/ricochet when
## kicked; keys/springs/p-switches simply tumble out as 'thrown' bodies.

signal picked_up(by_peer_id: int)
signal released(mode: String, launch_vel: Vector2)

# --- Physics constants (SMW-calibrated) ---
const GRAVITY: float = 1350.0
const MAX_FALL: float = 270.0
const KICK_SPEED_X: float = 220.0
const DROP_SPEED_X: float = 24.0
const THROW_UP_VEL: Vector2 = Vector2(36.0, -310.0)
const GROUND_FRICTION: float = 420.0

# --- Item state ---
var item_type: String = "shell"          # 'shell', 'p_switch', 'key', 'springboard', 'pow'
var state: String = "idle"               # 'idle', 'carried', 'sliding', 'thrown'
var carrier_peer_id: int = 0
var carrier_node: Node2D = null
var slides_on_kick: bool = true          # true for Koopa shells (wall ricochets), false for keys/springs/p-switches
var facing: int = 1

# --- Visuals ---
var _visual_root: Node2D = null
var _body_visual: ColorRect = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 64  # Layer 7 (bit 64): Carryable
	collision_mask = 1 | 2  # World + OneWay

	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(14.0, 14.0)
	shape.shape = rect
	shape.position = Vector2(0.0, -7.0)
	add_child(shape)

	_build_visuals()

func _physics_process(delta: float) -> void:
	step_carryable(delta)

# ------------------------------------------------------------------ public API

## A carrier grabs this item. Returns false when already held.
func pick_up(carrier: Node2D, p_peer_id: int) -> bool:
	if state == "carried":
		return false
	state = "carried"
	carrier_node = carrier
	carrier_peer_id = p_peer_id
	velocity = Vector2.ZERO
	picked_up.emit(p_peer_id)
	return true

## Lets go of this item. mode: 'drop' | 'kick' | 'throw_up'.
func release(mode: String, dir: int, carrier_vel: Vector2 = Vector2.ZERO) -> void:
	match mode:
		"drop":
			state = "idle"
			velocity = Vector2(float(dir) * DROP_SPEED_X, -20.0)
		"kick":
			if slides_on_kick:
				state = "sliding"
				velocity = Vector2(float(dir) * KICK_SPEED_X, 0.0)
			else:
				state = "thrown"
				velocity = Vector2(float(dir) * KICK_SPEED_X, -90.0)
		"throw_up":
			state = "thrown"
			velocity = Vector2(
				float(dir) * THROW_UP_VEL.x + carrier_vel.x * 0.35,
				THROW_UP_VEL.y
			)
	carrier_node = null
	carrier_peer_id = 0
	facing = dir
	released.emit(mode, velocity)

## One deterministic physics tick: carry-follow, gravity, shell sliding/ricochet,
## ground friction bleed-out for thrown bodies.
func step_carryable(delta: float) -> void:
	if state == "carried" and carrier_node != null:
		var facing_val: Variant = carrier_node.get("facing")
		var carrier_facing: float = float(facing_val) if typeof(facing_val) in [TYPE_INT, TYPE_FLOAT] else 1.0
		global_position = carrier_node.global_position + Vector2(carrier_facing * 12.0, -10.0)
		return

	# Gravity (all airborne / released states).
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)

	if state == "sliding":
		# Koopa-shell slide: constant speed, ricochets off walls.
		velocity.x = KICK_SPEED_X * float(facing)
	elif is_on_floor():
		# Ground friction bleeds horizontal speed to rest; thrown bodies settle to idle.
		velocity.x = move_toward(velocity.x, 0.0, GROUND_FRICTION * delta)
		if state == "thrown" and absf(velocity.x) < 8.0:
			state = "idle"

	move_and_slide()

	# Wall ricochet: bounce on the same frame the collision registers.
	if state == "sliding" and is_on_wall():
		facing = -facing
		velocity.x = KICK_SPEED_X * float(facing)

# ------------------------------------------------------------------ visuals

func _build_visuals() -> void:
	_visual_root = Node2D.new()
	_visual_root.name = "Visuals"
	add_child(_visual_root)

	_body_visual = ColorRect.new()
	_body_visual.name = "Body"
	_body_visual.position = Vector2(-7.0, -14.0)
	_body_visual.size = Vector2(14.0, 14.0)
	_body_visual.color = _tint_for(item_type)
	_visual_root.add_child(_body_visual)

func _tint_for(type: String) -> Color:
	match type:
		"shell":
			return Color("#3aa63a")   # green Koopa shell
		"p_switch":
			return Color("#3b6fe7")   # blue P-switch
		"key":
			return Color("#e0b53c")   # gold key
		"springboard":
			return Color("#d94f3a")   # red springboard
		_:
			return Color("#c8c8c8")