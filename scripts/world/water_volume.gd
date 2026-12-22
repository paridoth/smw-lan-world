extends Area2D
class_name WaterVolume

## M13 — Water volume: a translucent blue rectangular Area2D that flags any
## Player body overlapping it as in-water (swim physics live in player.gd).
## Collision layer 8 (bit 128): Water / Climbable, detects players (layer 4).

var volume_size: Vector2 = Vector2(160.0, 96.0)

func _ready() -> void:
	collision_layer = 128   # Layer 8 (bit 128): Water / Climbable
	collision_mask = 4      # Layer 3 (bit 4): Player
	monitoring = true

	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = volume_size
	shape.shape = rect
	add_child(shape)

	# Translucent blue water body (visual only).
	var body_visual := ColorRect.new()
	body_visual.name = "WaterBody"
	body_visual.position = Vector2(-volume_size.x * 0.5, -volume_size.y * 0.5)
	body_visual.size = volume_size
	body_visual.color = Color(0.18, 0.52, 0.95, 0.42)
	add_child(body_visual)

	# Bright 4px foam strip along the top surface.
	var foam := ColorRect.new()
	foam.name = "Foam"
	foam.position = Vector2(-volume_size.x * 0.5, -volume_size.y * 0.5)
	foam.size = Vector2(volume_size.x, 4.0)
	foam.color = Color("#98e0ff")
	add_child(foam)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node2D) -> void:
	if body.has_method("set_in_water"):
		body.set_in_water(true, get_surface_y())

func _on_body_exited(body: Node2D) -> void:
	if body.has_method("set_in_water"):
		body.set_in_water(false, 0.0)

## Y coordinate of the water's top surface in world space.
func get_surface_y() -> float:
	return global_position.y - volume_size.y * 0.5