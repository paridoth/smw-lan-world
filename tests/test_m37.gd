extends SceneTree

var _ran: bool = false
var _frames: int = 0

func _initialize() -> void:
	pass

func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2 or _ran:
		return false
	_ran = true
	_run_tests()
	return true

func _make_enemy(script_path: String, props: Dictionary) -> CharacterBody2D:
	var e := CharacterBody2D.new()
	e.set_script(load(script_path))
	for key in props:
		e.set(key, props[key])
	root.add_child(e)
	return e

func _run_tests() -> void:
	var ok: bool = true
	var koopa_script: String = "res://scripts/enemies/koopa.gd"

	# --- Green Paratroopa stomp chain: wings -> shell -> Beach Koopa defeat ---
	var kp := {&"koopa_color": "green", &"has_wings": true}
	var para: CharacterBody2D = _make_enemy(koopa_script, kp)
	para.is_active = true
	if para.enemy_type != "koopa_green":
		print("FAIL: Koopa enemy_type wrong: ", para.enemy_type)
		ok = false

	var wings_fired: Array[int] = [0]
	para.wings_lost.connect(func() -> void: wings_fired[0] += 1)
	var shell_nodes: Array[Node] = []
	var shell_colors: Array[String] = []
	para.shell_spawned.connect(func(s: Node, c: String) -> void:
		shell_nodes.append(s)
		shell_colors.append(c))

	var r1: Dictionary = para.apply_hit("stomp")
	if str(r1.get("result", "")) != "wings_lost" or int(r1.get("points", -1)) != 100 \
			or bool(r1.get("is_1up", true)) or wings_fired[0] != 1 or para.has_wings:
		print("FAIL: first stomp on Paratroopa wrong: ", r1, " has_wings=", para.has_wings)
		ok = false

	var r2: Dictionary = para.apply_hit("stomp")
	if str(r2.get("result", "")) != "unshelled" or int(r2.get("points", -1)) != 100 \
			or bool(r2.get("is_1up", true)):
		print("FAIL: second stomp on shelled Koopa wrong: ", r2)
		ok = false
	if not para.is_unshelled or shell_nodes.size() != 1 or shell_colors.size() != 1 \
			or shell_colors[0] != "green_shell":
		print("FAIL: shell eject / Beach Koopa transition wrong (unshelled=",
				para.is_unshelled, ", shells=", shell_nodes.size(), ")")
		ok = false

	var r3: Dictionary = para.apply_hit("stomp")
	if str(r3.get("result", "")) != "defeated" or not para.is_defeated:
		print("FAIL: third stomp did not defeat Beach Koopa: ", r3)
		ok = false

	# --- Spawned shell is a real kickable Carryable ---
	if shell_nodes.size() == 1:
		var shell := shell_nodes[0] as CharacterBody2D
		if shell == null or str(shell.item_type) != "shell":
			print("FAIL: spawned shell item_type wrong")
			ok = false
		elif str(shell.get_meta("shell_color")) != "green_shell":
			print("FAIL: spawned shell meta shell_color wrong: ", shell.get_meta("shell_color"))
			ok = false
		else:
			shell.release("kick", 1)
			if str(shell.state) != "sliding" or absf(shell.velocity.x - 220.0) > 1.0:
				print("FAIL: kicked shell wrong state/velocity: ", shell.state, " vx=", shell.velocity.x)
				ok = false

	# --- Red Koopa turns at ledges; Green keeps walking off ---
	var red: CharacterBody2D = _make_enemy(koopa_script, {&"koopa_color": "red"})
	var floor_body := StaticBody2D.new()
	var fs := CollisionShape2D.new()
	var fr := RectangleShape2D.new()
	fr.size = Vector2(200.0, 16.0)
	fs.shape = fr
	floor_body.add_child(fs)
	floor_body.position = Vector2(0.0, 200.0)
	root.add_child(floor_body)
	red.global_position = Vector2(0.0, 190.0)
	red.is_active = true
	for _i in range(6):  # land on the floor
		red.step_koopa(1.0 / 60.0, true)
	if not red.is_on_floor():
		print("FAIL: Red Koopa never landed on test floor")
		ok = false
	red.facing = 1
	var x_before_red: float = red.global_position.x
	red.step_koopa(1.0 / 60.0, false)  # no floor ahead -> must turn!
	if red.facing != -1 or red.velocity.x >= 0.0:
		print("FAIL: Red Koopa did not turn at ledge (facing=", red.facing, ")")
		ok = false
	red.step_koopa(1.0 / 60.0, true)
	if red.global_position.x >= x_before_red:
		print("FAIL: Red Koopa did not move back after turning")
		ok = false

	var green: CharacterBody2D = _make_enemy(koopa_script, {&"koopa_color": "green"})
	green.global_position = Vector2(0.0, 190.0)
	green.is_active = true
	for _i in range(6):
		green.step_koopa(1.0 / 60.0, true)
	green.facing = 1
	var x_before_green: float = green.global_position.x
	green.step_koopa(1.0 / 60.0, false)  # Green walks off ledges!
	if green.facing != 1 or green.velocity.x <= 0.0:
		print("FAIL: Green Koopa turned at ledge (should walk off)")
		ok = false
	green.step_koopa(1.0 / 60.0, false)
	if green.global_position.x <= x_before_green:
		print("FAIL: Green Koopa did not keep walking")
		ok = false

	# --- Other sources defeat immediately via super.apply_hit() ---
	var blue: CharacterBody2D = _make_enemy(koopa_script, {&"koopa_color": "blue"})
	blue.is_active = true
	var rf: Dictionary = blue.apply_hit("fire")
	if str(rf.get("result", "")) != "defeated" or not blue.is_defeated:
		print("FAIL: fire did not defeat Koopa: ", rf)
		ok = false

	if ok:
		print("PASS: M37")
		quit(0)
	else:
		print("FAIL: M37")
		quit(1)