extends Area2D
class_name KeyholeExit

## M32 — Iconic SMW secret-exit keyhole. A dark door silhouette with a golden
## rim and the classic keyhole cutout; inserting a carried key triggers the
## iris-out, unlocks the stage's 'secret' exit in WorldState and (optionally)
## requests a LAN area warp through NetworkManager.

signal secret_exit_triggered(peer_id: int, stage_id: String, target_area: String)

@export var stage_id: String = "sunlit_plains"
@export var target_area: String = "hub_meadow"
@export var target_spawn: String = "default"
var is_triggered: bool = false
var iris_progress: float = 0.0 # 0 = closed keyhole, 1 = fully opened iris

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 16   # Layer 5 (bit 16): Interactable
	collision_mask = 4 | 64 # Player + Carryable
	monitoring = true

	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(20.0, 24.0)
	shape.shape = rect
	add_child(shape)

	_build_visuals()

# ------------------------------------------------------------------ public API

## Unlocks this keyhole with a carried key node. Returns true when the secret
## exit triggers (first use only).
func try_unlock_with_key(key_node: Node, peer_id: int, world_state: Node = null, network_manager: Node = null) -> bool:
	if is_triggered:
		return false
	if key_node == null:
		return false
	if str(key_node.get("item_type")) != "key":
		return false

	is_triggered = true
	iris_progress = 1.0

	# The golden key is consumed at the door (SMW behavior).
	key_node.visible = false
	if key_node is CollisionObject2D:
		(key_node as CollisionObject2D).set_deferred("collision_layer", 0)

	if world_state != null:
		world_state.call("unlock_exit", stage_id, "secret", peer_id)
	if network_manager != null \
			and network_manager.has_method("request_area_warp") \
			and target_area != "":
		network_manager.call("request_area_warp", target_area, target_spawn)

	emit_signal("secret_exit_triggered", peer_id, stage_id, target_area)
	return true

## Convenience path: a player standing at the door inserts the key they carry.
func try_unlock_by_player(player: Node, world_state: Node = null, network_manager: Node = null) -> bool:
	if player == null:
		return false
	var carried: Variant = player.get("carried_item")
	if carried == null or not (carried is Node):
		return false
	var key_node := carried as Node
	if str(key_node.get("item_type")) != "key":
		return false
	return try_unlock_with_key(key_node, int(player.get("peer_id")), world_state, network_manager)

# ------------------------------------------------------------------ visuals

## Dark SMW door silhouette (#181828) with a golden rim and keyhole cutout.
func _build_visuals() -> void:
	var door := ColorRect.new()
	door.name = "Door"
	door.position = Vector2(-10.0, -24.0)
	door.size = Vector2(20.0, 24.0)
	door.color = Color("#181828")
	add_child(door)

	var rim := ColorRect.new()
	rim.name = "Rim"
	rim.position = Vector2(-10.0, -24.0)
	rim.size = Vector2(20.0, 2.0)
	rim.color = Color("#ffd828")
	add_child(rim)

	var keyhole_head := ColorRect.new()
	keyhole_head.name = "KeyholeHead"
	keyhole_head.position = Vector2(-3.0, -16.0)
	keyhole_head.size = Vector2(6.0, 6.0)
	keyhole_head.color = Color("#ffd828")
	add_child(keyhole_head)

	var keyhole_stem := ColorRect.new()
	keyhole_stem.name = "KeyholeStem"
	keyhole_stem.position = Vector2(-1.5, -10.0)
	keyhole_stem.size = Vector2(3.0, 6.0)
	keyhole_stem.color = Color("#ffd828")
	add_child(keyhole_stem)