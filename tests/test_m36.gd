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

func _make_enemy(script_path: String) -> CharacterBody2D:
	var e := CharacterBody2D.new()
	e.set_script(load(script_path))
	root.add_child(e)
	return e

func _run_tests() -> void:
	var ok: bool = true
	var gal_script: String = "res://scripts/enemies/galoomba.gd"
	var rex_script: String = "res://scripts/enemies/rex.gd"

	# --- Galoomba normal stomp flips it ---
	var g := _make_enemy(gal_script)
	g.is_active = true
	g.has_parachute = false
	var flipped_fired: Array[int] = [0]
	g.flipped_stunned.connect(func() -> void: flipped_fired[0] += 1)
	var r: Dictionary = g.apply_hit("stomp")
	if str(r.get("result", "")) != "flipped" or int(r.get("points", -1)) != 100 or bool(r.get("is_1up", true)):
		print("FAIL: stomp on Galoomba wrong result: ", r)
		ok = false
	if not g.is_flipped or flipped_fired[0] != 1:
		print("FAIL: Galoomba not flipped / signal missing")
		ok = false
	if g.collision_layer != 64:
		print("FAIL: flipped Galoomba collision_layer != 64 (got ", g.collision_layer, ")")
		ok = false

	# --- Recovery after 4.6s of stepping ---
	var recovered_fired: Array[int] = [0]
	g.recovered_from_flip.connect(func() -> void: recovered_fired[0] += 1)
	for _i in range(276):  # 276 * (1/60) ~= 4.6s
		g.step_galoomba(1.0 / 60.0)
	if g.is_flipped or recovered_fired[0] != 1:
		print("FAIL: Galoomba did not recover from flip")
		ok = false
	if g.collision_layer != 8:
		print("FAIL: recovered Galoomba collision_layer != 8 (got ", g.collision_layer, ")")
		ok = false

	# --- Spin stomps defeat immediately ---
	var g2 := _make_enemy(gal_script)
	g2.is_active = true
	var r2: Dictionary = g2.apply_hit("spin_stomp")
	if str(r2.get("result", "")) != "defeated" or not g2.is_defeated:
		print("FAIL: spin_stomp did not defeat Galoomba: ", r2)
		ok = false

	# --- Paragoomba falls slowly and drops parachute on landing ---
	var floor_body := StaticBody2D.new()
	var fs := CollisionShape2D.new()
	var fr := RectangleShape2D.new()
	fr.size = Vector2(200.0, 16.0)
	fs.shape = fr
	floor_body.add_child(fs)
	floor_body.position = Vector2(0.0, 200.0)
	root.add_child(floor_body)
	var pg := _make_enemy(gal_script)
	pg.has_parachute = true
	pg._ready()
	pg.is_active = true
	if pg.enemy_type != "paragoomba":
		print("FAIL: parachute Galoomba enemy_type wrong: ", pg.enemy_type)
		ok = false
	var y0: float = pg.global_position.y
	for _i in range(30):
		pg.step_galoomba(1.0 / 60.0)
	var fell_px: float = pg.global_position.y - y0
	var fell_speed: float = fell_px / (30.0 / 60.0)
	if fell_speed > 45.0 or fell_speed <= 0.0:
		print("FAIL: Paragoomba fall speed wrong (", fell_speed, " px/s)")
		ok = false
	var landed: bool = false
	for _i in range(360):
		pg.step_galoomba(1.0 / 60.0)
		if not pg.has_parachute:
			landed = true
			break
	if not landed or not pg.is_on_floor():
		print("FAIL: Paragoomba did not drop parachute on landing")
		ok = false

	# --- Rex: first stomp squishes, speeds up; second stomp defeats ---
	var rx := _make_enemy(rex_script)
	rx.is_active = true
	if int(rx.max_hp) != 2 or int(rx.hp) != 2 or rx.enemy_type != "rex":
		print("FAIL: Rex init wrong (hp=", rx.hp, ", type=", rx.enemy_type, ")")
		ok = false
	var squished_fired: Array[int] = [0]
	rx.squished.connect(func() -> void: squished_fired[0] += 1)
	var rr1: Dictionary = rx.apply_hit("stomp")
	if str(rr1.get("result", "")) != "damaged" or not rx.is_squished or int(rx.hp) != 1 or squished_fired[0] != 1:
		print("FAIL: Rex first stomp wrong: ", rr1, " is_squished=", rx.is_squished)
		ok = false
	var x_before: float = rx.global_position.x
	rx.step_rex(1.0 / 60.0)
	var moved: float = absf(rx.global_position.x - x_before) * 60.0
	if absf(moved - 96.0) > 2.0:
		print("FAIL: squished Rex speed wrong (", moved, " px/s)")
		ok = false
	var rr2: Dictionary = rx.apply_hit("stomp")
	if str(rr2.get("result", "")) != "defeated" or not rx.is_defeated:
		print("FAIL: Rex second stomp did not defeat: ", rr2)
		ok = false

	# --- Fresh Rex defeated by spin_stomp in 1 hit ---
	var rx2 := _make_enemy(rex_script)
	rx2.is_active = true
	var rr3: Dictionary = rx2.apply_hit("spin_stomp")
	if str(rr3.get("result", "")) != "defeated" or not rx2.is_defeated:
		print("FAIL: spin_stomp did not defeat fresh Rex in 1 hit: ", rr3)
		ok = false

	if ok:
		print("PASS: M36")
		quit(0)
	else:
		print("FAIL: M36")
		quit(1)