extends SceneTree

## M23 headless test: Yoshi Mount Core — mount/dismount, tongue grab
## (enemy + shell), spit, damage-flee absorb, and dismount launch hop.

const STEP: float = 1.0 / 60.0

var _frame_count: int = 0
var _ran: bool = false
var _ok: bool = true
var _mounted_events: Array[int] = []
var _dismounted_events: Array[int] = []
var _tongue_ate_events: Array[String] = []
var _spat_events: Array[String] = []

var _player: CharacterBody2D = null
var _yoshi: CharacterBody2D = null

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
	print("FAIL: M23 — ", message)
	_ok = false

func _on_mounted(rider_peer_id: int) -> void:
	_mounted_events.append(rider_peer_id)

func _on_dismounted(_rider_peer_id: int) -> void:
	pass # not asserted here beyond mount flow

func _on_tongue_ate(item_kind: String) -> void:
	_tongue_ate_events.append(item_kind)

func _on_spat(item_kind: String, _launch_vel: Vector2) -> void:
	_spat_events.append(item_kind)

func _run_tests() -> void:
	var player_script := load("res://scripts/player/player.gd") as GDScript
	var yoshi_script := load("res://scripts/world/yoshi_mount.gd") as GDScript
	if player_script == null or yoshi_script == null:
		_fail("could not load player/yoshi scripts")
		quit(1)
		return
	_player = player_script.new() as CharacterBody2D
	_player.name = "M23TestPlayer"
	root.add_child(_player)
	_player.configure(7, "Tester", Color("#e73b2f"), true)
	_yoshi = yoshi_script.new() as CharacterBody2D
	_yoshi.name = "M23TestYoshi"
	root.add_child(_yoshi)
	_yoshi.mounted.connect(_on_mounted)
	_yoshi.dismounted.connect(_on_dismounted)
	_yoshi.tongue_ate.connect(_on_tongue_ate)
	_yoshi.spat_item.connect(_on_spat)

	# --- 1) Mount: state, hook back-reference, and signal ---
	if String(_yoshi.get("state")) != "idle":
		_fail("fresh Yoshi should start 'idle'")
	if not bool(_yoshi.call("mount_player", _player)):
		_fail("mount_player(player) should succeed from idle")
	if String(_yoshi.get("state")) != "ridden":
		_fail("Yoshi state should be 'ridden' after mount")
	if _player.get("mounted_yoshi") != _yoshi:
		_fail("player.mounted_yoshi should reference the Yoshi")
	if _mounted_events.size() != 1 or _mounted_events[0] != 7:
		_fail("mounted signal should emit rider peer id 7 once")

	# --- 2) Tongue: eat an enemy in front, then grab a shell, then spit ---
	var enemy_script := load("res://scripts/world/test_enemy.gd") as GDScript
	var enemy := enemy_script.new() as CharacterBody2D
	root.add_child(enemy)
	enemy.global_position = _yoshi.global_position + Vector2(30.0, 0.0) # in front (facing right)
	_yoshi.set("_tongue_cooldown", 0.0)
	var ate: String = _yoshi.call("try_tongue_grab", [enemy])
	if ate != "enemy" or bool(enemy.get("is_defeated")) != true:
		_fail("tongue should defeat+swallow the enemy in front, got '" + ate + "'")
	if _tongue_ate_events.size() != 1 or _tongue_ate_events[0] != "enemy":
		_fail("tongue_ate('enemy') should have been emitted")

	var carryable_script := load("res://scripts/world/carryable.gd") as GDScript
	var shell := carryable_script.new() as CharacterBody2D
	root.add_child(shell)
	shell.global_position = _yoshi.global_position + Vector2(-30.0, 0.0) # behind; out of range
	_yoshi.call("spit_mouth_item") # mouth is empty (enemy was swallowed): no-op
	if String(_yoshi.get("mouth_contents")) != "":
		_fail("mouth should still be empty after enemy swallow + empty spit")
	_yoshi.set("facing", -1) # turn left toward the shell
	_yoshi.set("_tongue_cooldown", 0.0) # let the tongue re-arm after the swallow
	var held: String = _yoshi.call("try_tongue_grab", [shell])
	if held != "green_shell" or String(_yoshi.get("mouth_contents")) != "green_shell":
		_fail("tongue should hold 'green_shell' in mouth, got '" + held + "' / " \
				+ String(_yoshi.get("mouth_contents")))
	if shell.visible:
		_fail("consumed shell should be hidden")
	var spat: String = _yoshi.call("spit_mouth_item")
	if spat != "green_shell" or String(_yoshi.get("mouth_contents")) != "" \
			or _spat_events.size() != 1 or _spat_events[0] != "green_shell":
		_fail("spit_mouth_item should clear the mouth and emit spat_item('green_shell')")

	# --- 3) Damage while mounted: Yoshi absorbs, flees; rider unharmed ---
	_player.set_power_state("super")
	_yoshi.global_position = _player.global_position # re-sync after test tweaks
	var dmg_result: String = _player.take_damage()
	if dmg_result != "yoshi_fled":
		_fail("damage on Yoshi should return 'yoshi_fled', got '" + dmg_result + "'")
	if String(_player.get("power_state")) != "super":
		_fail("Yoshi absorb should preserve rider power_state ('super')")
	if float(_player.get("invuln_timer")) <= 0.0:
		_fail("Yoshi absorb should grant rider invuln_timer > 0")
	if _player.get("mounted_yoshi") != null:
		_fail("rider should be dismounted after Yoshi flees")
	if String(_yoshi.get("state")) != "fleeing":
		_fail("Yoshi should enter 'fleeing' state, got '" + String(_yoshi.get("state")) + "'")
	var x_before: float = _yoshi.global_position.x
	for i in range(10):
		_yoshi.call("step_yoshi", STEP)
	if absf(_yoshi.velocity.x) < 1.0 or _yoshi.global_position.x == x_before:
		_fail("fleeing Yoshi should be moving horizontally")

	# --- 4) Dismount launch: rider hops upward, Yoshi idles again ---
	root.remove_child(_yoshi)
	_yoshi.free()
	_yoshi = yoshi_script.new() as CharacterBody2D
	root.add_child(_yoshi)
	_yoshi.call("mount_player", _player)
	_player.set("velocity", Vector2(60.0, 10.0))
	_yoshi.call("dismount_player", true)
	var launch_v: Vector2 = _player.get("velocity")
	if launch_v.y > -260.0:
		_fail("dismount hop should launch rider with velocity.y <= -260.0, got " + str(launch_v.y))
	if String(_yoshi.get("state")) != "idle":
		_fail("Yoshi should return to 'idle' after dismount")

	# --- Cleanup ---
	root.remove_child(_player)
	_player.free()
	root.remove_child(_yoshi)
	_yoshi.free()
	if is_instance_valid(enemy):
		root.remove_child(enemy)
		enemy.free()
	if is_instance_valid(shell):
		root.remove_child(shell)
		shell.free()

	if _ok:
		print("PASS: M23")
	else:
		print("FAIL: M23 assertions failed")
	quit(0 if _ok else 1)