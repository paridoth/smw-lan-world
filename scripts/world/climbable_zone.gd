extends Area2D
class_name ClimbableZone

## M14 — Climbable zone: a vertical Area2D that flags overlapping Player bodies
## as able to climb (vine = vertical only, fence = vine + horizontal traversal).
## Collision layer 8 (bit 128): Water / Climbable, detects players (layer 4).

@export var zone_type: String = "vine"   # 'vine' or 'fence'
@export var zone_size: Vector2 = Vector2(16.0, 96.0)

func _ready() -> void:
	collision_layer = 128   # Layer 8 (bit 128): Water / Climbable
	collision_mask = 4      # Layer 3 (bit 4): Player
	monitoring = true

	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = zone_size
	shape.shape = rect
	add_child(shape)

	_build_visuals()

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _build_visuals() -> void:
	if zone_type == "fence":
		# Grey chain-link mesh with a border frame.
		var border := ColorRect.new()
		border.name = "FenceBorder"
		border.position = Vector2(-zone_size.x * 0.5, -zone_size.y * 0.5)
		border.size = zone_size
		border.color = Color("#586070")
		add_child(border)

		var mesh_area := ColorRect.new()
		mesh_area.name = "FenceMesh"
		mesh_area.position = Vector2(-zone_size.x * 0.5 + 1.0, -zone_size.y * 0.5 + 1.0)
		mesh_area.size = Vector2(zone_size.x - 2.0, zone_size.y - 2.0)
		mesh_area.color = Color("#9098a8")
		add_child(mesh_area)
	else:
		# Green vine stalk.
		var stalk := ColorRect.new()
		stalk.name = "VineStalk"
		stalk.position = Vector2(-zone_size.x * 0.5, -zone_size.y * 0.5)
		stalk.size = zone_size
		stalk.color = Color("#38a838")
		add_child(stalk)

func _on_body_entered(body: Node2D) -> void:
	if body.has_method("set_climbable_overlap"):
		body.set_climbable_overlap(true, zone_type)

func _on_body_exited(body: Node2D) -> void:
	if body.has_method("set_climbable_overlap"):
		body.set_climbable_overlap(false, zone_type)