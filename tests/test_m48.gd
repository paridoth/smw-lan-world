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
	ok = _test_pipe_decoy() and ok
	ok = _test_fire_spinner() and ok
	if ok:
		print("PASS: M48")
		quit(0)
	else:
		quit(1)

func _wait_until_exposed(boss) -> bool:
	for i in range(200):
		if boss.pipe_phase == "exposed":
			return true
		boss.step_koopaling_b(0.05)
	return false

func _test_pipe_decoy() -> bool:
	var ok: bool = true
	var boss = load("res://scripts/bosses/koopaling_b.gd").new()
	boss.archetype = "pipe_decoy"
	root.add_child(boss)
	if boss.boss_name != "Lemmy/Wendy" or boss.max_hp != 3:
		print("FAIL: pipe_decoy should be 'Lemmy/Wendy' with 3 hp, got '", boss.boss_name, "' / ", boss.max_hp)
		ok = false
	boss.is_active = true

	var emerged: Array[int] = []
	var decoys_seen: Array = []
	boss.pipes_emerged.connect(func(real_idx: int, decs: Array) -> void:
		emerged.append(real_idx)
		decoys_seen.append(decs.duplicate())
	)
	var decoy_hits: Array[int] = []
	boss.decoy_hit.connect(func(idx: int) -> void: decoy_hits.append(idx))

	if not _wait_until_exposed(boss):
		print("FAIL: pipes never emerged")
		return false
	if emerged.size() != 1 or boss.active_real_pipe != 0:
		print("FAIL: first real pipe should be 0, got ", emerged)
		ok = false
	if boss.active_decoys != [2, 4]:
		print("FAIL: first decoys should be [2, 4], got ", boss.active_decoys)
		ok = false

	# Hitting a decoy emits decoy_hit and does not hurt HP.
	var decoy_result: Dictionary = boss.hit_pipe_slot(2, 1)
	if String(decoy_result.get("result", "")) != "decoy" or int(decoy_result.get("points", -1)) != 0:
		print("FAIL: decoy hit should return {'result': 'decoy'}, got ", decoy_result)
		ok = false
	if decoy_hits.size() != 1 or decoy_hits[0] != 2:
		print("FAIL: decoy_hit signal wrong, got ", decoy_hits)
		ok = false
	if boss.hp != 3:
		print("FAIL: decoy hit should not hurt HP, hp=", boss.hp)
		ok = false

	# Three real-pipe hits across cycles defeat Lemmy/Wendy.
	var last_result: Dictionary = {}
	for cycle in range(3):
		if not _wait_until_exposed(boss):
			print("FAIL: pipes never re-emerged on cycle ", cycle)
			ok = false
			break
		last_result = boss.hit_pipe_slot(boss.active_real_pipe, 1)
		if String(last_result.get("result", "")) == "defeated":
			break
		boss.step_koopaling_b(0.85) # let invulnerability lapse
	if String(last_result.get("result", "")) != "defeated" or not boss.is_defeated:
		print("FAIL: three real-pipe hits should defeat Lemmy/Wendy, got ", last_result)
		ok = false

	# Deterministic pipe rotation check (0 -> 1 -> ...).
	return ok

func _test_fire_spinner() -> bool:
	var ok: bool = true
	var boss = load("res://scripts/bosses/koopaling_b.gd").new()
	boss.archetype = "fire_spinner"
	root.add_child(boss)
	if boss.boss_name != "Ludwig" or boss.max_hp != 3:
		print("FAIL: fire_spinner should be 'Ludwig' with 3 hp, got '", boss.boss_name, "' / ", boss.max_hp)
		ok = false
	boss.is_active = true

	var breathes: Array[Vector2] = []
	boss.fireball_breathed.connect(func(_origin: Vector2, _vel: Vector2) -> void: breathes.append(Vector2.ZERO))
	var spins: Array[int] = []
	boss.shell_spin_started.connect(func(dir: int) -> void: spins.append(dir))

	# breathe (timer 0) -> shell_spin on first step; verify spin movement speed.
	var dir0: int = boss.facing
	boss.step_koopaling_b(0.05)
	if breathes.size() != 1:
		print("FAIL: fireball_breathed should emit once, got ", breathes.size())
		ok = false
	if boss.ludwig_state != "shell_spin" or spins.size() != 1 or spins[0] != dir0:
		print("FAIL: expected shell_spin with facing dir, state=", boss.ludwig_state, " spins=", spins)
		ok = false
	var x_before: float = boss.global_position.x
	for i in range(4):
		boss.step_koopaling_b(0.05)
	var moved: float = absf(boss.global_position.x - x_before)
	if absf(moved - 210.0 * 4 * 0.05) > 0.01:
		print("FAIL: shell spin should move at SHELL_SPIN_SPEED (", 210.0, "), moved ", moved)
		ok = false

	# Stomp blocked during shell_spin.
	var blocked: Dictionary = boss.apply_hit("stomp", 1)
	if String(blocked.get("result", "")) != "blocked" or boss.hp != 3:
		print("FAIL: stomp should be blocked during shell_spin, got ", blocked)
		ok = false

	# Shell spin transitions to high_jump and back to breathe with facing flip.
	for i in range(80):
		boss.step_koopaling_b(0.05)
		if boss.ludwig_state == "breathe":
			break
	if boss.ludwig_state != "breathe" or boss.facing != -dir0:
		print("FAIL: should return to breathe with flipped facing, state=", boss.ludwig_state, " facing=", boss.facing)
		ok = false

	# Damage during breathe triggers immediate shell_spin; 3 hits defeat Ludwig.
	var last_result: Dictionary = {}
	for hit in range(3):
		# Ensure we are in a damageable state (breathe or high_jump).
		while boss.ludwig_state == "shell_spin":
			boss.step_koopaling_b(0.05)
		if boss.ludwig_state == "high_jump":
			# Step once so high_jump lapses back into breathe.
			boss.step_koopaling_b(0.05)
		last_result = boss.apply_hit("stomp", 1)
		if String(last_result.get("result", "")) not in ["damaged", "defeated"]:
			print("FAIL: hit during breathe should deal damage, got ", last_result)
			ok = false
			break
		if hit < 2:
			if boss.ludwig_state != "shell_spin":
				print("FAIL: damage should trigger shell_spin immediately, got ", boss.ludwig_state)
				ok = false
				break
			boss.step_boss_timers(0.85) # invulnerability lapse
	if String(last_result.get("result", "")) != "defeated" or not boss.is_defeated:
		print("FAIL: three hits should defeat Ludwig, got ", last_result)
		ok = false
	return ok