extends StaticBody2D
class_name DonutLift

## One-way "donut" block (M12).
## Stands on it briefly -> shakes, falls through, then respawns back at origin.
## Tracks standing players with a top-mounted sensor Area2D.

signal started_shaking()
signal started_falling()
signal respawned()

const SHAKE_DURATION: float = 0.55
const FALL_SPEED: float = 160.0
const FALL_DURATION: float = 1.5
const RESPAWN_DELAY: float = 2.0

const COLOR_TAN := Color("#d8a060")
const COLOR_ALERT := Color("#e07030")

@export var state: String = "idle"  # 'idle', 'shaking', 'falling', 'respawning'
@export var origin: Vector2 = Vector2.ZERO
var state_timer: float = 0.0

var _standing_players: Dictionary = {}
var _visual: ColorRect = null
var _shape: CollisionShape2D = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 2  # Layer 2: OneWay
	collision_mask = 0

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(16.0, 16.0)
	shape.shape = rect_shape
	shape.one_way_collision = true
	add_child(shape)
	_shape = shape

	_visual = ColorRect.new()
	_visual.color = COLOR_TAN
	_visual.position = Vector2(-8.0, -8.0)
	_visual.size = Vector2(16.0, 16.0)
	add_child(_visual)

	var hole := ColorRect.new()
	hole.color = Color("#402000")
	hole.position = Vector2(7.0, 7.0)
	hole.size = Vector2(2.0, 2.0)
	_visual.add_child(hole)

	var sensor := Area2D.new()
	sensor.name = "StandSensor"
	sensor.collision_layer = 16  # Layer 5: Interactable
	sensor.collision_mask = 4    # Layer 3: Player
	add_child(sensor)

	var sensor_shape := CollisionShape2D.new()
	var sensor_rect := RectangleShape2D.new()
	sensor_rect.size = Vector2(14.0, 4.0)
	sensor_shape.shape = sensor_rect
	sensor_shape.position = Vector2(0.0, -9.0)
	sensor.add_child(sensor_shape)

	sensor.body_entered.connect(_on_player_entered)
	sensor.body_exited.connect(_on_player_exited)

	if origin == Vector2.ZERO:
		origin = position

# ------------------------------------------------------------------ tracking

func _on_player_entered(body: Node) -> void:
	_standing_players[body.get_instance_id()] = true

func _on_player_exited(body: Node) -> void:
	_standing_players.erase(body.get_instance_id())

# ------------------------------------------------------------------ public API

## Advances the donut state machine. player_standing mirrors sensor tracking.
func step_donut(delta: float, player_standing: bool) -> void:
	match state:
		"idle":
			if player_standing:
				state = "shaking"
				state_timer = SHAKE_DURATION
				if _visual != null:
					_visual.color = COLOR_ALERT
				started_shaking.emit()
		"shaking":
			if not player_standing:
				state = "idle"
				position = origin
				if _visual != null:
					_visual.color = COLOR_TAN
			else:
				state_timer -= delta
				position.x = origin.x + randf_range(-1.5, 1.5)
				if state_timer <= 0.0:
					state = "falling"
					state_timer = FALL_DURATION
					started_falling.emit()
		"falling":
			position.y += FALL_SPEED * delta
			state_timer -= delta
			if state_timer <= 0.0:
				state = "respawning"
				state_timer = RESPAWN_DELAY
				visible = false
				if _shape != null:
					_shape.disabled = true
		"respawning":
			state_timer -= delta
			if state_timer <= 0.0:
				state = "idle"
				position = origin
				visible = true
				if _shape != null:
					_shape.disabled = false
				if _visual != null:
					_visual.color = COLOR_TAN
				respawned.emit()

func _physics_process(delta: float) -> void:
	step_donut(delta, _standing_players.size() > 0)