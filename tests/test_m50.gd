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
	var ok: bool = _test_clown_car()
	if ok:
		print("PASS: M50")
		quit(0)
	else:
		quit(1)

func _step_for(boss, duration: float) -> void:
	var steps: int = int(roundf(duration / 0.05))
	for i in range(steps):
		boss.step_clown_car(0.05)

func _test_clown_car() -> bool:
	var ok: bool = true
	var boss = load("res://scripts/bosses/clown_car_boss.gd").new()
	root.add_child(boss)
	if boss.boss_name != "King Koopa Clown Car" or boss.max_hp != 6:
		print("FAIL: expected 'King Koopa Clown Car' with 6 hp, got '", boss.boss_name, "' / ", boss.max_hp)
		ok = false
	boss.is_active = true

	var phase_events: Array[int] = []
	boss.boss_phase_changed.connect(func(p: int) -> void: phase_events.append(p))
	var fire_rain_events: Array[int] = []
	boss.fire_rain_started.connect(func(c: int) -> void: fire_rain_events.append(c))
	var mech_drops: Array[int] = []
	boss.mechakoopa_dropped.connect(func(_pos: Vector2) -> void: mech_drops.append(1))
	var ball_drops: Array[int] = []
	boss.bowling_ball_dropped.connect(func(_pos: Vector2) -> void: ball_drops.append(1))
	var defeated_events: Array[int] = []
	boss.boss_defeated.connect(func(_name: String, pid: int) -> void: defeated_events.append(pid))
	var credits_events: Array = []
	boss.lan_credits_triggered.connect(func(winning_peers: Array) -> void: credits_events.append(winning_peers))

	# Stomp/fire are blocked (only tossed Mechakoopas hurt the car).
	if String(boss.apply_hit("stomp", 1).get("result", "")) != "blocked" or boss.hp != 6:
		print("FAIL: stomp should be blocked with no HP loss")
		ok = false
	if String(boss.apply_hit("fire", 2).get("result", "")) != "blocked" or boss.hp != 6:
		print("FAIL: fire should be blocked with no HP loss")
		ok = false

	# Phase 1: hovering + Mechakoopa drops on timer.
	var start_pos: Vector2 = boss.global_position
	_step_for(boss, 0.6)
	if boss.global_position == start_pos:
		print("FAIL: clown car should hover (figure-8), position unchanged")
		ok = false
	_step_for(boss, 2.4) # DROP_INTERVAL elapses -> one drop
	if mech_drops.size() != 1:
		print("FAIL: phase 1 should drop 1 Mechakoopa after DROP_INTERVAL, got ", mech_drops.size())
		ok = false

	# Two Mechakoopa hits advance to phase 2 with fire rain.
	var hit1: Dictionary = boss.apply_hit("mechakoopa", 7)
	if String(hit1.get("result", "")) != "damaged" or boss.phase_hits != 1:
		print("FAIL: first mechakoopa should damage, got ", hit1)
		ok = false
	_step_for(boss, 0.9) # invuln_after_hit decay (also advances hover/drop timers)
	var hit2: Dictionary = boss.apply_hit("mechakoopa", 7)
	if String(hit2.get("result", "")) != "damaged" or boss.phase != 2:
		print("FAIL: two hits should advance to phase 2, got ", hit2, " phase=", boss.phase)
		ok = false
	if phase_events.size() != 1 or int(phase_events[0]) != 2:
		print("FAIL: boss_phase_changed(2) not emitted, events=", phase_events)
		ok = false
	if fire_rain_events.size() != 1 or int(fire_rain_events[0]) != 6:
		print("FAIL: fire_rain_started(6) not emitted, events=", fire_rain_events)
		ok = false
	if not boss.is_fire_raining:
		print("FAIL: is_fire_raining should be true during intermission")
		ok = false
	# During fire rain, mechakoopa hits are invuln.
	if String(boss.apply_hit("mechakoopa", 7).get("result", "")) != "invuln":
		print("FAIL: hit during fire rain should return 'invuln'")
		ok = false

	# Fire rain ends after ~1.5s; phase 2 drops BOTH mechakoopas and bowling balls.
	_step_for(boss, 1.6)
	if boss.is_fire_raining:
		print("FAIL: fire rain should end after 1.6s")
		ok = false
	var drops_before: int = mech_drops.size()
	var balls_before: int = ball_drops.size()
	_step_for(boss, 2.5) # next DROP_INTERVAL cycle in phase 2
	if mech_drops.size() != drops_before + 1 or ball_drops.size() != balls_before + 1:
		print("FAIL: phase 2 should drop Mechakoopa AND bowling ball, mech=", mech_drops.size() - drops_before, " balls=", ball_drops.size() - balls_before)
		ok = false

	# Two more hits advance to phase 3 (angry red).
	var hit3: Dictionary = boss.apply_hit("mechakoopa", 7)
	if String(hit3.get("result", "")) != "damaged" or boss.phase_hits != 1 or boss.phase != 2:
		print("FAIL: first phase-3-prep hit should damage in phase 2, got ", hit3)
		ok = false
	_step_for(boss, 0.9)
	var hit4: Dictionary = boss.apply_hit("mechakoopa", 7)
	if String(hit4.get("result", "")) != "damaged" or boss.phase != 3:
		print("FAIL: two more hits should advance to phase 3, got ", hit4, " phase=", boss.phase)
		ok = false

	# Phase 3 fire rain finishes, then the final two hits defeat the car.
	_step_for(boss, 1.6)
	if boss.is_fire_raining:
		print("FAIL: phase 3 fire rain should end after 1.6s")
		ok = false
	var hit5: Dictionary = boss.apply_hit("mechakoopa", 7)
	if String(hit5.get("result", "")) != "damaged":
		print("FAIL: phase-3 hit 1 should damage, got ", hit5)
		ok = false
	_step_for(boss, 0.9)
	var hit6: Dictionary = boss.apply_hit("mechakoopa", 7)
	if String(hit6.get("result", "")) != "defeated" or not boss.is_defeated:
		print("FAIL: final two hits should defeat the Clown Car, got ", hit6)
		ok = false

	if defeated_events.size() != 1 or int(defeated_events[0]) != 7:
		print("FAIL: boss_defeated should fire once with peer 7, events=", defeated_events)
		ok = false
	if credits_events.size() != 1 or (credits_events[0] as Array) != [7]:
		print("FAIL: lan_credits_triggered([7]) should fire on defeat, events=", credits_events)
		ok = false

	return ok