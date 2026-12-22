extends SceneTree

## M20 headless test: reserve item box & drop mechanic.
## Verifies SMW pickup priority (mushroom reserve on Super upgrade, mushroom
## banking when taking Fire/Cape), manual drops, auto-drop on damage downgrade,
## and a clean HUD update_reserve_box() pass.

const STEP: float = 1.0 / 60.0

var _frame_count: int = 0
var _ran: bool = false
var _ok: bool = true
var _drop_events: Array[String] = []
var _drop_positions: Array[Vector2] = []
var _player: CharacterBody2D = null

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle before building/verifying.
func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	if _frame_count < 2:
		_frame_count += 1
		return false
	_ran = true
	_run_tests()
	return true

func _fail(message: String) -> void:
	print("FAIL: M20 — ", message)
	_ok = false

func _on_reserve_dropped(peer_id: int, item_id: String, drop_pos: Vector2) -> void:
	_drop_events.append(item_id)
	_drop_positions.append(drop_pos)

func _run_tests() -> void:
	var player_script := load("res://scripts/player/player.gd") as GDScript
	if player_script == null:
		_fail("could not load res://scripts/player/player.gd")
		quit(1)
		return
	_player = player_script.new() as CharacterBody2D
	_player.name = "M20TestPlayer"
	root.add_child(_player)
	_player.configure(1, "Tester", Color("#e73b2f"), true)
	_player.global_position = Vector2(0.0, 0.0)
	_player.reserve_item_dropped.connect(_on_reserve_dropped)

	# --- 1) Small + mushroom -> Super, reserve box stays empty ---
	var result_one: String = _player.call("collect_powerup", "mushroom")
	if result_one != "equipped" or String(_player.get("power_state")) != "super":
		_fail("small + mushroom should equip 'super', got '" + result_one + "' / " \
				+ String(_player.get("power_state")))
	if String(_player.get("reserve_item")) != "":
		_fail("small + mushroom must NOT fill the reserve box")

	# --- 2) Super + fire_flower -> Fire, banking a 'mushroom' in the box ---
	var result_two: String = _player.call("collect_powerup", "fire_flower")
	if result_two != "equipped" or String(_player.get("power_state")) != "fire":
		_fail("super + fire_flower should equip 'fire', got '" + result_two + "' / " \
				+ String(_player.get("power_state")))
	if String(_player.get("reserve_item")) != "mushroom":
		_fail("super -> fire upgrade should reserve a 'mushroom', got '" \
				+ String(_player.get("reserve_item")) + "'")

	# --- 3) Fire + cape_feather -> Cape, banking a 'fire_flower' in the box ---
	var result_three: String = _player.call("collect_powerup", "cape_feather")
	if result_three != "equipped" or String(_player.get("power_state")) != "cape":
		_fail("fire + cape_feather should equip 'cape', got '" + result_three + "' / " \
				+ String(_player.get("power_state")))
	if String(_player.get("reserve_item")) != "fire_flower":
		_fail("fire -> cape upgrade should reserve a 'fire_flower', got '" \
				+ String(_player.get("reserve_item")) + "'")

	# --- 4) Manual drop returns the item, clears the box, emits above head ---
	var dropped: String = _player.call("drop_reserve_item")
	if dropped != "fire_flower":
		_fail("drop_reserve_item should return 'fire_flower', got '" + dropped + "'")
	if String(_player.get("reserve_item")) != "":
		_fail("drop_reserve_item should clear reserve_item")
	if _drop_events.size() != 1 or _drop_events[0] != "fire_flower":
		_fail("reserve_item_dropped should emit once with 'fire_flower'")
	elif (_drop_positions[0].y as float) >= (_player.global_position.y as float):
		_fail("drop_pos.y should sit ABOVE the player (drop_pos.y < position.y)")

	# --- 5) Auto-drop on damage downgrade (Super -> Small with mushroom) ---
	_player.set_power_state("super")
	_player.call("set_reserve_item", "mushroom")
	var damage_result: String = _player.take_damage()
	if damage_result != "downgraded" or String(_player.get("power_state")) != "small":
		_fail("damage from Super should downgrade to Small, got '" + damage_result + "' / " \
				+ String(_player.get("power_state")))
	if String(_player.get("reserve_item")) != "":
		_fail("damage downgrade should auto-drop the reserve item")
	if _drop_events.size() != 2 or _drop_events[1] != "mushroom":
		_fail("take_damage should emit reserve_item_dropped with 'mushroom'")

	# --- 6) HUD reserve box updates cleanly for every item ---
	var hud_script := load("res://scripts/ui/game_hud.gd") as GDScript
	if hud_script == null:
		_fail("could not load res://scripts/ui/game_hud.gd")
		quit(1)
		return
	var hud := hud_script.new() as CanvasLayer
	root.add_child(hud)  # _ready builds the UI
	hud.call("update_reserve_box", "cape_feather")
	hud.call("update_reserve_box", "mushroom")
	hud.call("update_reserve_box", "fire_flower")
	hud.call("update_reserve_box", "")
	root.remove_child(hud)
	hud.free()

	# --- Cleanup ---
	root.remove_child(_player)
	_player.free()

	if _ok:
		print("PASS: M20")
	else:
		print("FAIL: M20 assertions failed")
	quit(0 if _ok else 1)