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
	ok = _test_big_boo() and ok
	if ok:
		print("PASS: M49")
		quit(0)
	else:
		quit(1)

func _step_for(boss, duration: float) -> void:
	var steps: int = int(roundf(duration / 0.05))
	for i in range(steps):
		boss.step_big_boo(0.05)

func _test_big_boo() -> bool:
	var ok: bool = true
	var boss = load("res://scripts/bosses/big_boo_boss.gd").new()
	root.add_child(boss)
	if boss.boss_name != "Big Boo" or boss.max_hp != 3:
		print("FAIL: Big Boo should be named 'Big Boo' with 3 hp, got '", boss.boss_name, "' / ", boss.max_hp)
		ok = false
	boss.is_active = true

	var phase_events: Array[bool] = []
	boss.visibility_phase_changed.connect(func(mat: bool) -> void: phase_events.append(mat))
	var exit_events: Array[String] = []
	boss.secret_ghost_exit_unlocked.connect(func(sid: String, _pid: int) -> void: exit_events.append(sid))

	# Stomp and fire are blocked while materialized.
	if not boss.is_materialized:
		print("FAIL: Big Boo should start materialized")
		return false
	var stomp_res: Dictionary = boss.apply_hit("stomp", 1)
	if String(stomp_res.get("result", "")) != "blocked":
		print("FAIL: stomp should be blocked, got ", stomp_res)
		ok = false
	var fire_res: Dictionary = boss.apply_hit("fire", 1)
	if String(fire_res.get("result", "")) != "blocked" or boss.hp != 3:
		print("FAIL: fire should be blocked without HP loss, got ", fire_res)
		ok = false

	# Grab Block damages (hp 3 -> 2) and immediately phases Big Boo invisible.
	var hit1: Dictionary = boss.apply_hit("grab_block", 1)
	if String(hit1.get("result", "")) != "damaged" or boss.hp != 2:
		print("FAIL: grab_block should damage hp 3 -> 2, got ", hit1, " hp=", boss.hp)
		ok = false
	if boss.is_materialized or phase_events.size() != 1 or bool(phase_events[0]):
		print("FAIL: damage should phase Big Boo out and emit visibility_phase_changed(false), got ", phase_events)
		ok = false

	# While invisible, grab_block passes right through (no damage).
	var phased_res: Dictionary = boss.apply_hit("grab_block", 1)
	if String(phased_res.get("result", "")) != "phased" or boss.hp != 2:
		print("FAIL: invisible grab_block should return 'phased', got ", phased_res)
		ok = false

	# Stepping 2.1s re-materializes Big Boo.
	_step_for(boss, 2.1)
	if not boss.is_materialized or phase_events.size() != 2 or bool(phase_events[1]) == false:
		print("FAIL: stepping 2.1s should re-materialize Big Boo, events=", phase_events)
		ok = false

	# Two more grab_block hits defeat Big Boo (phasing out between each hit).
	var last_result: Dictionary = {}
	for hit in range(2):
		last_result = boss.apply_hit("grab_block", 1)
		if String(last_result.get("result", "")) == "defeated":
			break
		if boss.is_materialized or hit == 1:
			print("FAIL: unexpected state after hit ", hit, ": ", last_result)
			ok = false
			break
		_step_for(boss, 2.1) # phase back in for the next hit
	if String(last_result.get("result", "")) != "defeated" or not boss.is_defeated:
		print("FAIL: two more grab_block hits should defeat Big Boo, got ", last_result)
		ok = false

	if exit_events.size() != 1 or exit_events[0] != boss.stage_id:
		print("FAIL: secret_ghost_exit_unlocked should fire once with stage id, got ", exit_events)
		ok = false

	return ok