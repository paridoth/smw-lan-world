extends SceneTree

## M24 headless test: Yoshi Shell Powers — classic SMW Yoshi-color x
## shell-color matrix, fire breath spread, wing flap launch, and the
## landing-stomp quake defeat.

var _frame_count: int = 0
var _ran: bool = false
var _ok: bool = true
var _fire_breath_events: Array[Array] = []
var _quake_events: Array[Vector2] = []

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
	print("FAIL: M24 — ", message)
	_ok = false

func _on_fire_breath(directions: Array) -> void:
	_fire_breath_events.append(directions)

func _on_stomp_quake(center: Vector2, _radius: float) -> void:
	_quake_events.append(center)

func _check_matrix(color_name: String, shell: String, expect_fire: bool, \
		expect_wings: bool, expect_stomp: bool, label: String) -> void:
	_yoshi.set("yoshi_color", color_name)
	_yoshi.set("mouth_contents", shell)
	var powers: Dictionary = _yoshi.call("get_active_shell_powers")
	if bool(powers["fire"]) != expect_fire or bool(powers["wings"]) != expect_wings \
			or bool(powers["stomp"]) != expect_stomp:
		_fail("%s: expected fire=%s wings=%s stomp=%s, got %s" \
				% [label, str(expect_fire), str(expect_wings), str(expect_stomp), str(powers)])

func _run_tests() -> void:
	var player_script := load("res://scripts/player/player.gd") as GDScript
	var yoshi_script := load("res://scripts/world/yoshi_mount.gd") as GDScript
	if player_script == null or yoshi_script == null:
		_fail("could not load player/yoshi scripts")
		quit(1)
		return
	_player = player_script.new() as CharacterBody2D
	_player.name = "M24TestPlayer"
	root.add_child(_player)
	_player.configure(7, "Tester", Color("#e73b2f"), true)
	_yoshi = yoshi_script.new() as CharacterBody2D
	_yoshi.name = "M24TestYoshi"
	root.add_child(_yoshi)
	_yoshi.fire_breath_spat.connect(_on_fire_breath)
	_yoshi.stomp_quake_triggered.connect(_on_stomp_quake)

	# --- 1) Empty mouth => no powers ---
	var powers: Dictionary = _yoshi.call("get_active_shell_powers")
	if bool(powers["fire"]) or bool(powers["wings"]) or bool(powers["stomp"]):
		_fail("empty mouth should grant no shell powers, got %s" % str(powers))

	# --- 2) Full 4x4 SMW Yoshi x Shell color matrix (green row) ---
	_check_matrix("green", "green_shell", false, false, false, "Green + green_shell")
	_check_matrix("green", "red_shell", true, false, false, "Green + red_shell")
	_check_matrix("green", "blue_shell", false, true, false, "Green + blue_shell")
	_check_matrix("green", "yellow_shell", false, false, true, "Green + yellow_shell")

	# --- 3) Red Yoshi + green shell => fire breath spread on spit ---
	_yoshi.call("mount_player", _player)
	if String(_yoshi.get("state")) != "ridden":
		_fail("Yoshi should be 'ridden' after mount")
	_check_matrix("red", "green_shell", true, false, false, "Red + green_shell")
	_yoshi.set("facing", 1)
	var spat: String = _yoshi.call("spit_mouth_item")
	if spat != "fire_breath":
		_fail("Red Yoshi spitting a green shell should return 'fire_breath', got '" + spat + "'")
	if String(_yoshi.get("mouth_contents")) != "":
		_fail("mouth should be cleared after fire breath")
	if _fire_breath_events.size() != 1:
		_fail("fire_breath_spat should emit exactly once, emitted %d" % _fire_breath_events.size())
	else:
		var dirs: Array = _fire_breath_events[0]
		if dirs.size() != 3 or dirs[0] != Vector2(200.0, -45.0) \
				or dirs[1] != Vector2(210.0, 0.0) or dirs[2] != Vector2(200.0, 45.0):
			_fail("fire breath should emit 3 spread vectors, got %s" % str(dirs))

	# --- 4) Blue Yoshi + green shell => wing flap launch ---
	_check_matrix("blue", "green_shell", false, true, false, "Blue + green_shell")
	if _yoshi.call("try_wing_flap") != true:
		_fail("try_wing_flap() should return true for blue wings Yoshi while ridden")
	var rv: Vector2 = _player.get("velocity")
	if absf(rv.y - -190.0) > 0.001:
		_fail("wing flap should set rider velocity.y == -190.0, got " + str(rv.y))
	# No wings power => no flap.
	_yoshi.set("mouth_contents", "green_shell")
	_yoshi.set("yoshi_color", "green")
	if _yoshi.call("try_wing_flap") != false:
		_fail("try_wing_flap() should return false without the wings power")

	# --- 5) Yellow Yoshi + green shell => landing stomp quake ---
	_check_matrix("yellow", "green_shell", false, false, true, "Yellow + green_shell")
	var enemy_script := load("res://scripts/world/test_enemy.gd") as GDScript
	if enemy_script == null:
		_fail("could not load test_enemy script")
		quit(1)
		return
	var near_enemy := enemy_script.new() as CharacterBody2D
	root.add_child(near_enemy)
	near_enemy.global_position = _yoshi.global_position + Vector2(40.0, 0.0)
	var far_enemy := enemy_script.new() as CharacterBody2D
	root.add_child(far_enemy)
	far_enemy.global_position = _yoshi.global_position + Vector2(200.0, 0.0)
	var defeated_count: int = _yoshi.call("trigger_landing_stomp", [near_enemy, far_enemy])
	if defeated_count != 1:
		_fail("stomp should defeat exactly the nearby enemy (1), got " + str(defeated_count))
	if not bool(near_enemy.get("is_defeated")) or near_enemy.visible:
		_fail("nearby enemy should be defeated and hidden by the stomp quake")
	if bool(far_enemy.get("is_defeated")):
		_fail("far enemy outside the quake radius must survive")
	if _quake_events.size() != 1 or _quake_events[0] != _yoshi.global_position:
		_fail("stomp_quake_triggered should emit once at Yoshi's position")

	# --- 6) True SMW combo: Blue Yoshi + yellow shell => wings AND stomp ---
	_check_matrix("blue", "yellow_shell", false, true, true, "Blue + yellow_shell (combo)")
	if _yoshi.call("try_wing_flap") != true:
		_fail("combo Yoshi should still flap with blue-body/yellow-shell powers")
	_player.set("velocity", Vector2(0.0, 0.0))

	# --- Cleanup ---
	root.remove_child(_player)
	_player.free()
	root.remove_child(_yoshi)
	_yoshi.free()
	root.remove_child(near_enemy)
	near_enemy.free()
	root.remove_child(far_enemy)
	far_enemy.free()

	if _ok:
		print("PASS: M24")
	else:
		print("FAIL: M24 assertions failed")
	quit(0 if _ok else 1)