extends "res://scripts/world/carryable.gd"
class_name PSwitch

## M28 — Blue & silver P-Switches (SMW mechanic).
## A pressable, carryable switch. Blue swaps live coins <-> solid blocks for a
## short window; silver converts active enemies into collectible silver coins.
## All effects revert cleanly when the activation timer expires.

# --- Signals ---
signal activated(switch_color: String, peer_id: int, duration: float)
signal expired(switch_color: String)

# --- Constants ---
const ACTIVE_DURATION: float = 9.0

const COLOR_BLUE := Color("#3878f0")
const COLOR_SILVER := Color("#d0d8e0")

# --- State ---
var switch_color: String = "blue"   # 'blue' (coins <-> blocks) or 'silver' (enemies -> coins)
var is_pressed: bool = false
var active_timer: float = 0.0
var _swapped_coins: Array = []      # CoinPickup nodes solidified while pressed
var _swapped_blocks: Array = []     # solid blocks turned into collectible coins while pressed
var _silver_coins_spawned: int = 0

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	item_type = "p_switch"
	slides_on_kick = false
	super()
	if _body_visual != null:
		_body_visual.color = COLOR_BLUE if switch_color == "blue" else COLOR_SILVER
	var label := Label.new()
	label.name = "PLabel"
	label.text = "P"
	label.position = Vector2(-3.0, -14.0)
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_color", Color("#f8f8f8"))
	add_child(label)

func _physics_process(delta: float) -> void:
	super(delta)
	step_p_switch(delta)

# ------------------------------------------------------------------ public API

## Presses this switch. Blue swaps coins/blocks, silver defeats enemies into
## silver coins for ACTIVE_DURATION seconds. Returns true when accepted.
func press_switch(peer_id: int, area_root: Node = null) -> bool:
	if is_pressed or state == "carried":
		return false
	is_pressed = true
	active_timer = ACTIVE_DURATION
	visible = false
	set_deferred("collision_layer", 0)

	if area_root != null:
		_apply_area_effect(area_root)

	activated.emit(switch_color, peer_id, ACTIVE_DURATION)
	return true

## One deterministic tick of the activation countdown. Reverts all swaps and
## emits expired() when the timer runs out.
func step_p_switch(delta: float) -> void:
	if not is_pressed or active_timer <= 0.0:
		return
	active_timer -= delta
	if active_timer > 0.0:
		return

	for coin in _swapped_coins:
		var coin_node := coin as Node
		if coin_node != null and is_instance_valid(coin_node):
			coin_node.remove_meta("p_swapped_solid")
			if coin_node is Area2D:
				(coin_node as Area2D).monitoring = true
	for block in _swapped_blocks:
		var block_node := block as Node
		if block_node == null or not is_instance_valid(block_node):
			continue
		block_node.remove_meta("p_swapped_coin")
		var broken: Variant = block_node.get("is_broken")
		if broken != null and bool(broken):
			continue  # shattered bricks stay gone
		var tb_state: Variant = block_node.get("state")
		if tb_state != null and String(tb_state) == "shattered":
			continue  # shattered turn blocks stay gone
		var body := block_node as CollisionObject2D
		if body != null:
			body.collision_layer = 1

	_swapped_coins.clear()
	_swapped_blocks.clear()

	# The switch reappears so it can be pressed again (SMW blink-out).
	is_pressed = false
	visible = true
	set_deferred("collision_layer", 64)
	expired.emit(switch_color)

# ------------------------------------------------------------------ internals

func _apply_area_effect(area_root: Node) -> void:
	for child in area_root.get_children():
		if child == null or child == self:
			continue
		if switch_color == "blue":
			_swap_child_blue(child)
		elif switch_color == "silver":
			_convert_child_silver(child)

func _swap_child_blue(child: Node) -> void:
	# Coins become temporary solid blocks.
	if child.get("is_collected_global") != null \
			and not bool(child.get("is_collected_global")):
		child.set_meta("p_swapped_solid", true)
		if child is Area2D:
			(child as Area2D).monitoring = false
		_swapped_coins.append(child)
		return
	# Solid blocks become pass-through coin placeholders.
	var is_brick := child.get("is_broken") != null
	var is_turn_block := child.get("spin_timer") != null and child.get("state") != null
	if not (is_brick or is_turn_block):
		return
	var solid := false
	if is_brick:
		solid = not bool(child.get("is_broken"))
	else:
		solid = String(child.get("state")) == "solid"
	if not solid:
		return
	child.set_meta("p_swapped_coin", true)
	var body := child as CollisionObject2D
	if body != null:
		body.collision_layer = 0
	_swapped_blocks.append(child)

func _convert_child_silver(child: Node) -> void:
	# Active enemies convert into collectible silver coins.
	if child.get("is_defeated") == null or bool(child.get("is_defeated")):
		return
	child.set("is_defeated", true)
	child.visible = false
	child.set_meta("silver_coin_converted", true)
	_silver_coins_spawned += 1