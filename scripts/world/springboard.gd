extends "res://scripts/world/carryable.gd"
class_name Springboard

## M16 — Portable springboard (SMW yellow/red spring). A carryable that the
## player can drop or kick, and stand on top of to bounce. Holding jump when
## landing on it produces the classic tall timed bounce.

signal spring_launched(player: Node, velocity_y: float)

# --- Bounce constants (SMW-calibrated) ---
const BOUNCE_NORMAL: float = -270.0     # standard hop off the pad
const BOUNCE_TIMED_HIGH: float = -430.0 # jump held => tall timed bounce

var _top_sensor: Area2D = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	item_type = "springboard"
	slides_on_kick = false
	super()
	_build_top_sensor()
	_build_spring_visuals()

## One-way-feel sensor sitting on top of the pad; players crossing it get
## bounced by the player-side contact handler via bounce_player().
func _build_top_sensor() -> void:
	_top_sensor = Area2D.new()
	_top_sensor.name = "TopBounceSensor"
	_top_sensor.collision_layer = 16 # Layer 5 (bit 16): Interactable
	_top_sensor.collision_mask = 4   # Layer 3 (bit 4): Player
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(14.0, 6.0)
	shape.shape = rect
	shape.position = Vector2(0.0, -14.0)
	_top_sensor.add_child(shape)
	add_child(_top_sensor)

## Retro red/silver spring coil: silver base plate + red coil body.
func _build_spring_visuals() -> void:
	if _body_visual != null:
		var plate := ColorRect.new()
		plate.name = "SpringPlate"
		plate.position = Vector2(-7.0, -3.0)
		plate.size = Vector2(14.0, 3.0)
		plate.color = Color("#c8c8c8") # silver base plate
		if _visual_root != null:
			_visual_root.add_child(plate)

# ------------------------------------------------------------------ public API

## Bounces a player standing on the pad. jump_held produces the tall timed
## bounce. Returns the applied vertical velocity (0.0 when not applicable).
func bounce_player(player: Node, jump_held: bool = false) -> float:
	if state == "carried" or player == null:
		return 0.0
	var vel_y: float = BOUNCE_TIMED_HIGH if jump_held else BOUNCE_NORMAL
	var p_vel: Vector2 = player.get("velocity")
	player.set("velocity", Vector2(p_vel.x, vel_y))
	spring_launched.emit(player, vel_y)
	return vel_y