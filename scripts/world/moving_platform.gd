extends AnimatableBody2D
class_name MovingPlatform

## One-way moving platform (M12).
## Rides along a linear path or a circular orbit, carrying players via
## sync_to_physics. Retro girder/cloud visual built in code.

@export var mode: String = "linear"  # 'linear' or 'circular'
@export var origin: Vector2 = Vector2.ZERO
@export var travel_offset: Vector2 = Vector2(96.0, 0.0)
@export var period: float = 3.0
@export var radius: float = 48.0
@export var angular_speed: float = 1.5
@export var platform_size: Vector2 = Vector2(48.0, 12.0)

var elapsed: float = 0.0

var _visual: ColorRect = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	sync_to_physics = true
	collision_layer = 2  # Layer 2: OneWay
	collision_mask = 0

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = platform_size
	shape.shape = rect_shape
	shape.one_way_collision = true
	add_child(shape)

	_visual = ColorRect.new()
	_visual.position = Vector2(-platform_size.x * 0.5, -platform_size.y * 0.5)
	_visual.size = platform_size
	_visual.color = Color("#b8b8f8") if mode == "circular" else Color("#c88838")
	add_child(_visual)

	var outline := ColorRect.new()
	outline.position = Vector2.ZERO
	outline.size = Vector2(platform_size.x, 2.0)
	outline.color = Color("#f8f8f8") if mode == "circular" else Color("#f8d878")
	_visual.add_child(outline)

	if origin == Vector2.ZERO:
		origin = position

# ------------------------------------------------------------------ movement

## Advances the platform along its path. Safe to call manually in tests.
func step_platform(delta: float) -> void:
	elapsed += delta
	if mode == "linear":
		var t: float = 0.5 - 0.5 * cos(elapsed * TAU / maxf(period, 0.1))
		position = origin + travel_offset * t
	else:
		position = origin + Vector2(cos(elapsed * angular_speed), sin(elapsed * angular_speed)) * radius

func _physics_process(delta: float) -> void:
	step_platform(delta)