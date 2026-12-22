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
	var ws := root.get_node_or_null("WorldState")
	if ws == null:
		ws = load("res://autoload/world_state.gd").new()
		ws.name = "WorldState"
		root.add_child(ws)
	ws.reset_state()

	var ok: bool = true

	# --- build boss + arena ---
	var boss_script := load("res://scripts/bosses/boss_base.gd")
	var boss = boss_script.new()
	boss.boss_name = "Test Boss"
	root.add_child(boss)

	var arena = load("res://scripts/bosses/boss_arena.gd").new()
	arena.stage_id = "castle_1"
	root.add_child(arena)
	arena.bind_boss(boss)

	if arena.state != "waiting":
		print("FAIL: arena should start in 'waiting', got ", arena.state)
		ok = false

	# --- peer 1 enters: fight starts, boss at base hp ---
	var started_fired: Array[bool] = [false]
	arena.fight_started.connect(func(_stage_id: String) -> void: started_fired[0] = true)
	if not arena.player_enter_arena(1):
		print("FAIL: peer 1 enter returned false")
		ok = false
	if arena.state != "active":
		print("FAIL: state should be 'active', got ", arena.state)
		ok = false
	if not started_fired[0]:
		print("FAIL: fight_started not emitted")
		ok = false
	if boss.max_hp != 3 or boss.hp != 3:
		print("FAIL: boss hp after 1 player should be 3/3, got ", boss.max_hp, "/", boss.hp)
		ok = false
	if not bool(boss.get("is_active")):
		print("FAIL: boss is_active not set true")
		ok = false

	# --- peer 2 late-joins mid-fight: allowed in, hp scales up ---
	var late_fired: Array[bool] = [false]
	arena.late_player_joined.connect(func(_pid: int, _total: int) -> void: late_fired[0] = true)
	if not arena.player_enter_arena(2):
		print("FAIL: peer 2 late-join returned false")
		ok = false
	if not late_fired[0]:
		print("FAIL: late_player_joined not emitted")
		ok = false
	if boss.max_hp != 5 or boss.hp != 5:
		print("FAIL: boss hp should scale to 5/5, got ", boss.max_hp, "/", boss.hp)
		ok = false

	# --- defeating the boss triggers victory + castle demolished + exit unlock ---
	var won_fired: Array[bool] = [false]
	var won_stage: Array[String] = [""]
	var won_demolished: Array[bool] = [false]
	arena.fight_won.connect(func(stage_id: String, demolished: bool) -> void:
		won_fired[0] = true
		won_stage[0] = stage_id
		won_demolished[0] = demolished)

	for i in range(5):
		if i > 0:
			boss.step_boss_timers(0.9)
		boss.apply_hit("stomp", 1, 0)
	if not boss.is_defeated or not won_fired[0]:
		print("FAIL: boss defeat/fight_won flow failed")
		ok = false
	if arena.state != "victory" or not arena.castle_demolished:
		print("FAIL: arena victory/castle_demolished flow failed")
		ok = false
	if won_stage[0] != "castle_1" or not won_demolished[0]:
		print("FAIL: fight_won payload wrong")
		ok = false

	# --- invuln check: fresh hits blocked while timer is up ---
	# rebuild a clean scenario to test invuln deterministically
	var boss2 = boss_script.new()
	root.add_child(boss2)
	boss2.scale_for_players(2)
	if boss2.max_hp != 5 or boss2.hp != 5:
		print("FAIL: scale_for_players(2) should give 5/5 hp, got ", boss2.max_hp, "/", boss2.hp)
		ok = false
	var r1: Dictionary = boss2.apply_hit("stomp", 1, 0)
	if String(r1["result"]) != "damaged":
		print("FAIL: first hit should be 'damaged', got ", r1["result"])
		ok = false
	if boss2.boss_invuln_timer <= 0.0:
		print("FAIL: invuln timer not armed after hit")
		ok = false
	var r2: Dictionary = boss2.apply_hit("stomp", 1, 0)
	if String(r2["result"]) != "invuln":
		print("FAIL: immediate 2nd hit should return 'invuln', got ", r2["result"])
		ok = false
	boss2.step_boss_timers(0.9)
	if boss2.boss_invuln_timer > 0.0:
		print("FAIL: invuln timer not cleared after 0.9s, got ", boss2.boss_invuln_timer)
		ok = false

	# --- defeat flow on boss2 wired to its own arena ---
	var arena2 = load("res://scripts/bosses/boss_arena.gd").new()
	root.add_child(arena2)
	arena2.bind_boss(boss2)
	var won2: Array[bool] = [false]
	arena2.fight_won.connect(func(_stage_id: String, _demolished: bool) -> void: won2[0] = true)
	if not arena2.player_enter_arena(1):
		print("FAIL: arena2 peer 1 enter failed")
		ok = false
	boss2.step_boss_timers(0.9)
	var total_hits: int = 6
	var saw_defeat: bool = false
	for i in range(total_hits):
		if i > 0:
			boss2.step_boss_timers(0.9)
		var r: Dictionary = boss2.apply_hit("stomp", 1, 0)
		if String(r["result"]) == "defeated":
			saw_defeat = true
	if not saw_defeat or not boss2.is_defeated:
		print("FAIL: boss2 never reported defeat")
		ok = false
	if arena2.state != "victory" or not arena2.castle_demolished or not won2[0]:
		print("FAIL: victory flow failed (state=", arena2.state,
			" demolished=", arena2.castle_demolished, " fight_won=", won2[0], ")")
		ok = false
	if not bool(ws.is_exit_unlocked("castle_1", "normal")):
		print("FAIL: WorldState normal exit for castle_1 not unlocked")
		ok = false

	if ok:
		print("PASS: M45")
		quit(0)
	else:
		quit(1)