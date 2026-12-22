extends StaticBody2D
class_name NoteBlock

## Solid "note block" (M12). White retro block with a musical note face;
## players who touch its top sensor get bounced upward. Holding jump
## yields the higher bounce, as in SMW.

signal player_bounced(player: Node, bounce_vel_y: float)

const BOUNCE_NORMAL: float = -240.0
const BOUNCE_HIGH: float = -360.0

var _visual: ColorRect = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 1  # Layer 1: World
	collision_mask = 0

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(16.0, 16.0)
	shape.shape = rect_shape
	add_child(shape)

	_visual = ColorRect.new()
	_visual.color = Color("#f8f8f8")
	_visual.position = Vector2(-8.0, -8.0)
	_visual.size = Vector2(16.0, 16.0)
	add_child(_visual)

	var label := Label.new()
	label.text = "\u266a"
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color("#383838"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = Vector2(-8.0, -8.0)
	label.size = Vector2(16.0, 16.0)
	_visual.add_child(label)

	var sensor := Area2D.new()
	sensor.name = "BounceSensor"
	sensor.collision_layer = 16  # Layer 5: Interactable
	sensor.collision_mask = 4    # Layer 3: Player
	add_child(sensor)

	var sensor_shape := CollisionShape2D.new()
	var sensor_rect := RectangleShape2D.new()
	sensor_rect.size = Vector2(14.0, 4.0)
	sensor_shape.shape = sensor_rect
	sensor_shape.position = Vector2(0.0, -9.0)
	sensor.add_child(sensor_shape)

	sensor.body_entered.connect(_on_bounce_body_entered)

# ------------------------------------------------------------------ sensors

func _on_bounce_body_entered(body: Node) -> void:
	if body is CharacterBody2D and (body as CharacterBody2D).velocity.y >= 0.0:
		bounce_player(body, false)

# ------------------------------------------------------------------ public API

## Bounces the given player upward. Returns the vertical velocity applied.
func bounce_player(player: Node, jump_held: bool = false) -> float:
	var vel_y: float = BOUNCE_HIGH if jump_held else BOUNCE_NORMAL
	var cur_vel: Vector2 = player.get("velocity")
	player.set("velocity", Vector2(cur_vel.x, vel_y))
	player_bounced.emit(player, vel_y)
	return vel_y