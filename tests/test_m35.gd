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

func _make_enemy(max_hp: int = 1) -> CharacterBody2D:
	var e := CharacterBody2D.new()
	e.set_script(load("res://scripts/enemies/enemy_base.gd"))
	e.max_hp = max_hp
	root.add_child(e)
	return e

func _run_tests() -> void:
	var ok: bool = true

	# --- Activation radius ---
	var enemy := _make_enemy()
	var player := CharacterBody2D.new()
	root.add_child(player)
	player.global_position = Vector2(enemy.global_position.x + 600.0, enemy.global_position.y)
	if enemy.update_activation([player]):
		print("FAIL: enemy activated at 600px")
		ok = false
	if enemy.is_active:
		print("FAIL: is_active true at 600px")
		ok = false
	player.global_position = Vector2(enemy.global_position.x + 400.0, enemy.global_position.y)
	var activated_fired: Array[int] = [0]
	enemy.activated.connect(func() -> void: activated_fired[0] += 1)
	if not enemy.update_activation([player]):
		print("FAIL: enemy did not activate within 420px")
		ok = false
	if not enemy.is_active or activated_fired[0] != 1:
		print("FAIL: activated signal / is_active wrong")
		ok = false

	# --- Damage matrix ---
	var immune := _make_enemy()
	immune.fire_immune = true
	var r1: Dictionary = immune.apply_hit("fire")
	if str(r1.get("result", "")) != "blocked":
		print("FAIL: fire on fire-immune enemy not blocked (got ", r1.get("result"), ")")
		ok = false
	var r2: Dictionary = immune.apply_hit("stomp")
	if str(r2.get("result", "")) != "defeated" or int(r2.get("points", -1)) != 100:
		print("FAIL: stomp on fire-immune enemy wrong result: ", r2)
		ok = false

	var tough := _make_enemy(2)
	var damaged_fired: Array[int] = [0]
	tough.damaged.connect(func(_hp: int, _s: String) -> void: damaged_fired[0] += 1)
	var r3: Dictionary = tough.apply_hit("stomp")
	if str(r3.get("result", "")) != "damaged" or damaged_fired[0] != 1 or tough.hp != 1:
		print("FAIL: first hit on hp=2 enemy wrong: ", r3)
		ok = false
	var r4: Dictionary = tough.apply_hit("stomp")
	if str(r4.get("result", "")) != "defeated" or not tough.is_defeated:
		print("FAIL: second hit on hp=2 enemy wrong: ", r4)
		ok = false

	# --- Combo ladder (static helper called via loaded script resource) ---
	var ladder_script: GDScript = load("res://scripts/enemies/enemy_base.gd")
	var s_c0: Dictionary = ladder_script.compute_combo_reward(0)
	var s_c3: Dictionary = ladder_script.compute_combo_reward(3)
	var s_c7: Dictionary = ladder_script.compute_combo_reward(7)
	var s_c8: Dictionary = ladder_script.compute_combo_reward(8)
	if int(s_c0.get("points", -1)) != 100 or bool(s_c0.get("is_1up", true)):
		print("FAIL: combo index 0 wrong: ", s_c0)
		ok = false
	if int(s_c3.get("points", -1)) != 800 or bool(s_c3.get("is_1up", true)):
		print("FAIL: combo index 3 wrong: ", s_c3)
		ok = false
	if int(s_c7.get("points", -1)) != 8000 or bool(s_c7.get("is_1up", true)):
		print("FAIL: combo index 7 wrong: ", s_c7)
		ok = false
	if int(s_c8.get("points", -1)) != 0 or not bool(s_c8.get("is_1up", false)):
		print("FAIL: combo index 8 should award 1UP: ", s_c8)
		ok = false

	# --- reset_enemy restores state ---
	var dead := _make_enemy()
	dead.global_position = Vector2(500.0, -300.0)
	dead.apply_hit("stomp")
	if not dead.is_defeated or dead.visible:
		print("FAIL: stomp did not defeat enemy")
		ok = false
	dead.reset_enemy()
	if dead.collision_layer != 8:
		print("FAIL: reset_enemy did not restore collision_layer (got ", dead.collision_layer, ")")
		ok = false
	if dead.hp != 1 or not dead.visible or dead.is_defeated or dead.is_active:
		print("FAIL: reset_enemy did not restore hp/visible/flags")
		ok = false
	if dead.global_position != dead.spawn_origin:
		print("FAIL: reset_enemy did not restore spawn_origin position")
		ok = false
	if dead.velocity != Vector2.ZERO:
		print("FAIL: reset_enemy left nonzero velocity")
		ok = false

	if ok:
		print("PASS: M35")
		quit(0)
	else:
		print("FAIL: M35")
		quit(1)