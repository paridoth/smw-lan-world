extends StaticBody2D
class_name TriangularBlock

## M16 — Classic SMW triangular corner block. When the player sprints into its
## ramp face while moving fast, the slope converts horizontal run-speed into a
## vertical wall-run boost (SMW's "yellow/red triangle launch").

signal wall_run_triggered(player: Node, boost_vel: Vector2)

# --- Trigger constants (SMW-calibrated) ---
const MIN_TRIGGER_SPEED: float = 120.0   # minimum horizontal run speed needed
const WALL_RUN_UP_VEL: float = -280.0    # vertical launch impulse

## 1 = ramp facing left (run RIGHT -> launch up); -1 = ramp facing right.
var facing: int = 1

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 1 # Layer 1 (bit 1): World — solid for everyone
	collision_mask = 0

	var poly := CollisionPolygon2D.new()
	poly.polygon = PackedVector2Array([
		Vector2(-8.0, 8.0),   # bottom-left corner of the 16x16 cell
		Vector2(8.0, 8.0),   # bottom-right corner
		Vector2(8.0, -8.0),  # top-right apex (right-facing ramp when facing = -1)
	])
	add_child(poly)

	var visual := Polygon2D.new()
	visual.name = "TriVisual"
	visual.polygon = PackedVector2Array([
		Vector2(-8.0, 8.0),
		Vector2(8.0, 8.0),
		Vector2(8.0, -8.0),
	])
	visual.color = Color("#e8a33c") # golden-orange block face
	add_child(visual)

	_build_trigger_sensor()

## Trigger volume straddling the ramp face; the player-side contact handler
## calls try_trigger_wall_run() when the player overlaps it while sprinting.
func _build_trigger_sensor() -> void:
	var sensor := Area2D.new()
	sensor.name = "WallRunTrigger"
	sensor.collision_layer = 16 # Layer 5 (bit 16): Interactable
	sensor.collision_mask = 4   # Layer 3 (bit 4): Player
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(20.0, 18.0)
	shape.shape = rect
	sensor.add_child(shape)
	add_child(sensor)

# ------------------------------------------------------------------ public API

## Attempts a wall-run boost for a fast-sprinting player hitting the ramp.
## Returns true when the launch was applied.
func try_trigger_wall_run(player: Node) -> bool:
	if player == null:
		return false
	var p_vel: Vector2 = player.get("velocity")
	if (facing == 1 and p_vel.x >= MIN_TRIGGER_SPEED) or \
			(facing == -1 and p_vel.x <= -MIN_TRIGGER_SPEED):
		var boost := Vector2(float(facing) * 40.0, WALL_RUN_UP_VEL)
		player.set("velocity", boost)
		wall_run_triggered.emit(player, boost)
		return true
	return false