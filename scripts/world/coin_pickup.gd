extends Area2D
class_name CoinPickup

## Synced floating coin (M08). Overlapping a player collects it and awards
## +1 coin; per-peer or globally shared depending on the party rule.

signal collected(peer_id: int)

const COLOR_COIN := Color("#ffd828")
const COLOR_SHINE := Color("#fff8a0")

@export var coin_id: String = ""
var is_collected_global: bool = false
var _collected_by_peers: Dictionary = {}  # peer_id (int) -> true

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 16  # Layer 5: Interactable
	collision_mask = 4    # Layer 3: Player
	monitoring = true
	name = coin_id if not coin_id.is_empty() else name

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(10.0, 14.0)
	shape.shape = rect_shape
	add_child(shape)

	var body := ColorRect.new()
	body.color = COLOR_COIN
	body.position = Vector2(-5.0, -7.0)
	body.size = Vector2(10.0, 14.0)
	add_child(body)

	var shine := ColorRect.new()
	shine.color = COLOR_SHINE
	shine.position = Vector2(-3.0, -5.0)
	shine.size = Vector2(3.0, 8.0)
	add_child(shine)

	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node) -> void:
	if not body is CharacterBody2D:
		return
	var local_id := get_multiplayer().get_unique_id() if get_multiplayer() != null else 1
	var nm: Node = null
	if get_tree() != null:
		nm = get_tree().root.get_node_or_null("NetworkManager")
	collect_by(local_id, true, nm)

# ------------------------------------------------------------------ public API

## Collects this coin on behalf of peer_id. Returns true when the collection succeeds.
func collect_by(peer_id: int, is_local: bool = true, network_manager: Node = null) -> bool:
	var shared := _resolve_shared_pickups(network_manager)
	if shared:
		if is_collected_global:
			return false
		is_collected_global = true
		visible = false
		monitoring = false
	else:
		if _collected_by_peers.has(peer_id):
			return false
		_collected_by_peers[peer_id] = true
		if is_local:
			visible = false

	if network_manager != null:
		network_manager.call("add_coin_for_player", peer_id, 1)
	collected.emit(peer_id)
	return true

static func _resolve_shared_pickups(network_manager: Node) -> bool:
	if network_manager == null:
		return false
	var rules: Variant = network_manager.get("party_rules")
	if not rules is Dictionary:
		return false
	var value: Variant = (rules as Dictionary).get("shared_pickups", false)
	return bool(value)

## Instantiates one CoinPickup per layout anchor entry of an AreaBuilder area node.
const SELF_PATH := "res://scripts/world/coin_pickup.gd"

static func spawn_for_area(area_node: Node2D) -> Array:
	var coins: Array = []
	if area_node == null:
		return coins
	var anchors: Dictionary = area_node.get_meta("layout_anchors", {})
	var positions: Array = anchors.get("coins", []) if anchors.has("coins") else []
	for i in range(positions.size()):
		var coin: CoinPickup = (load(SELF_PATH) as GDScript).new()
		coin.coin_id = "%s_c%d" % [str(area_node.name), i]
		area_node.add_child(coin)  # _ready() runs here (parent is in tree)
		coin.position = positions[i]
		coins.append(coin)
	return coins