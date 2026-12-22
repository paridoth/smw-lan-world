extends Area2D
class_name SurfaceModifierZone

## M17 — Surface modifier zone: a translucent Area2D that registers itself on
## overlapping Player bodies so they can query ice friction / conveyor carry /
## wind acceleration. Detection only (layer 5 Interactable, mask Player).

@export var modifier_type: String = "ice"   # 'ice', 'conveyor', 'wind'
@export var zone_size: Vector2 = Vector2(96.0, 24.0)
@export var force_x: float = 60.0           # conveyor belt speed (px/s) or wind acceleration (px/s^2); + right, - left
@export var friction_scale: float = 0.22    # low friction multiplier for 'ice'
@export var wind_period: float = 4.0        # periodic gust cycle for 'wind' (active half the period)
var wind_active: bool = true

var _cycle_accum: float = 0.0

func _ready() -> void:
	collision_layer = 16  # Layer 5 (bit 16): Interactable
	collision_mask = 4    # Layer 3 (bit 4): Player
	monitoring = true

	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = zone_size
	shape.shape = rect
	add_child(shape)

	# Subtle translucent visual tinted by modifier type (visual only).
	var visual := ColorRect.new()
	visual.name = "ZoneVisual"
	visual.position = Vector2(-zone_size.x * 0.5, -zone_size.y * 0.5)
	visual.size = zone_size
	visual.color = _visual_tint()
	add_child(visual)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _visual_tint() -> Color:
	match modifier_type:
		"conveyor":
			return Color(0.28, 0.30, 0.34, 0.55)   # dark metallic strip
		"wind":
			return Color(0.85, 0.93, 1.0, 0.18)    # pale sky haze
		_:
			return Color(0.62, 0.92, 0.98, 0.22)   # icy cyan

## Advances periodic gust timing for 'wind' zones: active for the first half
## of each wind_period cycle, dormant for the second half.
func step_zone(delta: float) -> void:
	if modifier_type != "wind":
		return
	if wind_period <= 0.0:
		return
	_cycle_accum += delta
	wind_active = fmod(_cycle_accum, wind_period) < wind_period * 0.5

func _physics_process(delta: float) -> void:
	step_zone(delta)

func _on_body_entered(body: Node2D) -> void:
	if body.has_method("add_modifier_zone"):
		body.add_modifier_zone(self)

func _on_body_exited(body: Node2D) -> void:
	if body.has_method("remove_modifier_zone"):
		body.remove_modifier_zone(self)