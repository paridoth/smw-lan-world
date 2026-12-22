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
	var boss_script := load("res://scripts/bosses/reznor_boss.gd")
	var boss = boss_script.new()
	root.add_child(boss)

	if boss.boss_name != "Reznor" or boss.max_hp != 4:
		print("FAIL: boss should be 'Reznor' with 4 hp, got '", boss.boss_name, "' / ", boss.max_hp)
		ok = false

	if boss.get_alive_count() != 4:
		print("FAIL: should start with 4 alive rhinos, got ", boss.get_alive_count())
		ok = false

	# --- slot geometry: all 4 slots sit at WHEEL_RADIUS around center, 90 deg apart ---
	for i in range(4):
		var pos: Vector2 = boss.get_slot_world_pos(i)
		var dist: float = (pos - boss.global_position).length()
		if absf(dist - 84.0) > 0.5:
			print("FAIL: slot ", i, " distance from center ", dist)
			ok = false
	for i in range(4):
		var a: Vector2 = boss.get_slot_world_pos(i) - boss.global_position
		var b: Vector2 = boss.get_slot_world_pos((i + 1) % 4) - boss.global_position
		var dot: float = a.normalized().dot(b.normalized())
		if absf(dot) > 0.01:
			print("FAIL: slots ", i, " and next should be 90 deg apart, dot=", dot)
			ok = false

	# --- rotation + fire breathing ---
	var fire_slots: Array[int] = []
	boss.fireball_breathed.connect(func(slot_index: int, _origin: Vector2) -> void: fire_slots.append(slot_index))
	if not boss.is_active:
		boss.is_active = true
	var angle_before: float = boss.wheel_angle
	for i in range(30):
		boss.step_reznor(0.1)
	if absf(boss.wheel_angle - angle_before - 3.0 * 1.15) > 0.001:
		print("FAIL: wheel did not rotate as expected, angle=", boss.wheel_angle)
		ok = false
	# 30 * 0.1 = 3.0 s elapsed > FIRE_INTERVAL (2.2), so at least one breath must have fired
	if fire_slots.is_empty():
		print("FAIL: fireball_breathed never emitted within FIRE_INTERVAL (2.2s)")
		ok = false
	else:
		var pos: Vector2 = boss.get_slot_world_pos(fire_slots[0])
		if (pos - boss.global_position).length() < 80.0:
			print("FAIL: fireball origin not on the wheel rim")
			ok = false

	# --- arena victory binding ---
	var arena = load("res://scripts/bosses/boss_arena.gd").new()
	arena.stage_id = "castle_2"
	root.add_child(arena)
	arena.bind_boss(boss)
	if not arena.player_enter_arena(1):
		print("FAIL: arena peer 1 enter failed")
		ok = false
	var won_fired: Array[bool] = [false]
	arena.fight_won.connect(func(_stage_id: String, _demolished: bool) -> void: won_fired[0] = true)

	# --- bump flow ---
	var defeats: Array[int] = []
	boss.rhino_defeated.connect(func(slot_index: int, remaining_rhinos: int, _pid: int) -> void:
		defeats.append(slot_index * 10 + remaining_rhinos))
	var crumble_fired: Array[bool] = [false]
	boss.floor_crumble_started.connect(func() -> void: crumble_fired[0] = true)

	if not boss.bump_platform_from_below(0, 1):
		print("FAIL: bump slot 0 should return true")
		ok = false
	if boss.get_alive_count() != 3 or boss.floor_crumbling:
		print("FAIL: after 1 defeat expected 3 alive, no crumble; got ", boss.get_alive_count(), "/", boss.floor_crumbling)
		ok = false
	if defeats.is_empty() or defeats[0] != 3:
		print("FAIL: rhino_defeated signal payload wrong")
		ok = false

	if boss.bump_platform_from_below(0, 1):
		print("FAIL: bumping slot 0 twice should return false")
		ok = false

	if not boss.bump_platform_from_below(2, 2):
		print("FAIL: bump slot 2 should return true")
		ok = false
	if boss.get_alive_count() != 2 or not boss.floor_crumbling or not crumble_fired[0]:
		print("FAIL: after 2 defeats expected 2 alive + crumble started; got ",
			boss.get_alive_count(), "/", boss.floor_crumbling, "/", crumble_fired[0])
		ok = false

	if not boss.bump_platform_from_below(1, 3) or not boss.bump_platform_from_below(3, 4):
		print("FAIL: bumping slots 1 & 3 should return true")
		ok = false
	if boss.get_alive_count() != 0 or not bool(boss.is_defeated):
		print("FAIL: all rhinos down should defeat boss")
		ok = false
	if not won_fired[0] or arena.state != "victory":
		print("FAIL: BossArena victory flow failed (state=", arena.state, ")")
		ok = false

	if boss.bump_platform_from_below(2, 1):
		print("FAIL: bump after defeat should return false")
		ok = false

	if ok:
		print("PASS: M46")
		quit(0)
	else:
		quit(1)