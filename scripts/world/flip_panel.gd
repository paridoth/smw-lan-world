extends Area2D
class_name FlipPanel

## M14 — Wire-frame flip panel: a 32x32 yellow-framed Area2D that flips a
## climbing player to the opposite side of a wire fence (fence_side -1 / +1).
## Collision layer 8 (bit 128): Water / Climbable, detects players (layer 4).

signal panel_flipped(player: Node, new_side: int)

@export var cooldown_sec: float = 0.35
var _cooldown: float = 0.0

func _ready() -> void:
	collision_layer = 128   # Layer 8 (bit 128): Water / Climbable
	collision_mask = 4      # Layer 3 (bit 4): Player
	monitoring = true

	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(32.0, 32.0)
	shape.shape = rect
	add_child(shape)

	# Yellow-framed flip panel visual.
	var frame := ColorRect.new()
	frame.name = "PanelFrame"
	frame.position = Vector2(-16.0, -16.0)
	frame.size = Vector2(32.0, 32.0)
	frame.color = Color("#e8c030")
	add_child(frame)

	var inner := ColorRect.new()
	inner.name = "PanelInner"
	inner.position = Vector2(-14.0, -14.0)
	inner.size = Vector2(28.0, 28.0)
	inner.color = Color("#e8c030").darkened(0.5)
	add_child(inner)

func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)

## Flips a climbing player to the opposite fence side. Returns false while on
## cooldown, when `player` is null, or when the player isn't currently climbing.
func try_flip_player(player: Node) -> bool:
	if _cooldown > 0.0 or player == null or not bool(player.get("is_climbing")):
		return false
	var cur_side: int = int(player.get("fence_side"))
	var new_side: int = -1 if cur_side >= 0 else 1
	player.set("fence_side", new_side)
	_cooldown = cooldown_sec
	panel_flipped.emit(player, new_side)
	return true