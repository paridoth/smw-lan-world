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

func _run_tests() -> void:
	var ok: bool = true
	ok = _test_tilter() and ok
	ok = _test_climber() and ok
	if ok:
		print("PASS: M47")
		quit(0)
	else:
		quit(1)

func _test_tilter() -> bool:
	var ok: bool = true
	var boss = load("res://scripts/bosses/koopaling_a.gd").new()
	root.add_child(boss)
	if boss.boss_name != "Iggy/Larry" or boss.max_hp != 3:
		print("FAIL: tilter should be 'Iggy/Larry' with 3 hp, got '", boss.boss_name, "' / ", boss.max_hp)
		ok = false
	boss.is_active = true
	boss.global_position = Vector2(boss.platform_center_x, boss.floor_y)

	var shots: Array[int] = [0]
	boss.magic_ball_fired.connect(func(_origin: Vector2, _vel: Vector2) -> void: shots[0] += 1)

	# Tilt oscillates and magic balls fire every 1.8s (run 4s in fixed steps).
	var saw_nonzero_tilt: bool = false
	for i in range(80):
		boss.step_koopaling(0.05)
		if absf(boss.platform_tilt_rad) > 0.001:
			saw_nonzero_tilt = true
	if not saw_nonzero_tilt:
		print("FAIL: platform_tilt_rad never left zero")
		ok = false
	if shots[0] < 2:
		print("FAIL: magic_ball_fired should have emitted >=2 times in 4s, got ", shots[0])
		ok = false

	# Repeated stomps push the Koopaling into the lava.
	var lava_hits: Array[int] = []
	boss.knocked_into_lava.connect(func(pid: int) -> void: lava_hits.append(pid))
	var boss_defeats: Array[String] = []
	boss.boss_defeated.connect(func(name: String, _pid: int) -> void: boss_defeats.append(name))

	boss.global_position = Vector2(boss.platform_center_x, boss.floor_y)
	boss.facing = 1
	var last_result: Dictionary = {}
	for i in range(6):
		last_result = boss.apply_hit("stomp", 2)
		if String(last_result["result"]) == "defeated":
			break
	if String(last_result.get("result", "")) != "defeated" or int(last_result.get("points", 0)) != 1000:
		print("FAIL: tilter should be defeated by lava push with 1000 points, got ", last_result)
		ok = false
	if not boss.is_defeated:
		print("FAIL: tilter is_defeated should be true after lava push")
		ok = false
	if lava_hits != [2]:
		print("FAIL: knocked_into_lava should emit with peer 2, got ", lava_hits)
		ok = false
	if boss_defeats.size() != 1 or boss_defeats[0] != "Iggy/Larry":
		print("FAIL: boss_defeated should fire once for 'Iggy/Larry', got ", boss_defeats)
		ok = false
	return ok

func _test_climber() -> bool:
	var ok: bool = true
	var boss = load("res://scripts/bosses/koopaling_a.gd").new()
	boss.archetype = "climber"
	root.add_child(boss)
	if boss.boss_name != "Morton/Roy":
		print("FAIL: climber boss_name should be 'Morton/Roy', got '", boss.boss_name, "'")
		ok = false
	boss.is_active = true
	boss.global_position = Vector2(240.0, boss.floor_y)
	boss.facing = 1

	var slams: Array[float] = []
	boss.ground_slam_stun.connect(func(dur: float) -> void: slams.append(dur))
	var player := {"is_dead": false, "global_position": Vector2(200.0, boss.floor_y)}

	# Drive the full state loop until the slam lands (bounded).
	var states_seen: Array[String] = []
	var last_state: String = ""
	var slam_done: bool = false
	for i in range(400):
		if boss.climber_state != last_state:
			states_seen.append(boss.climber_state)
			last_state = boss.climber_state
		boss.step_koopaling(0.05, [player])
		if not slams.is_empty():
			slam_done = true
			break
	var expected: Array[String] = ["walk", "climb_wall", "ceiling_stalk", "drop_slam"]
	var idx: int = 0
	for s in states_seen:
		if idx < expected.size() and s == expected[idx]:
			idx += 1
	if idx < expected.size() or states_seen.is_empty() or states_seen[0] != "walk":
		print("FAIL: climber state loop wrong, got ", states_seen)
		ok = false
	if not slam_done or slams.size() != 1 or absf(slams[0] - 0.75) > 0.001:
		print("FAIL: ground_slam_stun(0.75) should fire exactly once, got ", slams)
		ok = false
	if absf(boss.global_position.y - boss.floor_y) > 0.001:
		print("FAIL: climber should land at floor_y=", boss.floor_y, ", y=", boss.global_position.y)
		ok = false

	# Standard 3-stomp defeat with invuln decay in between.
	boss.is_defeated = false
	boss.hp = boss.max_hp
	boss.boss_invuln_timer = 0.0
	var r1: Dictionary = boss.apply_hit("stomp", 1)
	boss.step_boss_timers(0.85)
	var r2: Dictionary = boss.apply_hit("stomp", 1)
	boss.step_boss_timers(0.85)
	var r3: Dictionary = boss.apply_hit("stomp", 1)
	if String(r1.get("result", "")) != "damaged" or String(r2.get("result", "")) != "damaged":
		print("FAIL: first two stomps should be 'damaged', got ", r1, " / ", r2)
		ok = false
	if String(r3.get("result", "")) != "defeated" or not boss.is_defeated:
		print("FAIL: third stomp should defeat the climber, got ", r3)
		ok = false
	return ok