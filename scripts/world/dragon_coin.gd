extends Area2D
class_name DragonCoin

## SMW-style Dragon Coin (M33). Tall golden coin hidden in each stage; the
## five-per-stage set gates secret exits. Host-authoritative bookkeeping via
## WorldState + NetworkManager when available.

signal collected(peer_id: int, stage_id: String, coin_index: int)

const COLOR_COIN := Color("#ffd828")
const COLOR_GLEAM := Color("#fff8a0")

@export var stage_id: String = "sunlit_plains"
## Which of the five Dragon Coins this pickup represents (0..4).
@export var coin_index: int = 0
var is_collected: bool = false

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 16  # Layer 5: Interactable
	collision_mask = 4    # Layer 3: Player
	monitoring = true

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(14.0, 24.0)
	shape.shape = rect_shape
	add_child(shape)

	# Tall golden SMW Dragon Coin body.
	var body := ColorRect.new()
	body.color = COLOR_COIN
	body.position = Vector2(-7.0, -12.0)
	body.size = Vector2(14.0, 24.0)
	add_child(body)

	# Bright gleam strip on the left edge.
	var gleam := ColorRect.new()
	gleam.color = COLOR_GLEAM
	gleam.position = Vector2(-5.0, -9.0)
	gleam.size = Vector2(3.0, 14.0)
	add_child(gleam)

	# Embossed 'D' emblem in the center.
	var emblem := Label.new()
	emblem.text = "D"
	emblem.add_theme_font_size_override("font_size", 12)
	emblem.add_theme_color_override("font_color", COLOR_GLEAM)
	emblem.position = Vector2(-4.0, -7.0)
	add_child(emblem)

# ------------------------------------------------------------------ public API

## Collects this Dragon Coin on behalf of `player`. Returns true when the
## collection succeeds, false when already collected or player is null.
func collect_by_player(player: Node, world_state: Node = null, network_manager: Node = null) -> bool:
	if is_collected or player == null:
		return false
	is_collected = true
	visible = false
	set_deferred("monitoring", false)

	var pid: int = int(player.get("peer_id")) if "peer_id" in player else 1
	if world_state != null and world_state.has_method("collect_dragon_coin"):
		world_state.collect_dragon_coin(stage_id, coin_index)
	if network_manager != null and network_manager.has_method("add_coin_for_player"):
		network_manager.add_coin_for_player(pid, 5)

	collected.emit(pid, stage_id, coin_index)
	return true