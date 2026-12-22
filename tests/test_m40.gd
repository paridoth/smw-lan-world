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

func _make_enemy(script_path: String, props: Dictionary, pos: Vector2) -> CharacterBody2D:
	var e := CharacterBody2D.new()
	e.set_script(load(script_path))
	for key in props:
		e.set(key, props[key])
	root.add_child(e)
	e.global_position = pos
	return e

func _make_player(peer: int, pos: Vector2) -> CharacterBody2D:
	var p := CharacterBody2D.new()
	var s := GDScript.new()
	s.source_code = "extends CharacterBody2D\nvar peer_id: int = 1\nvar is_dead: bool = false\n"
	s.reload()
	p.set_script(s)
	root.add_child(p)
	p.set("peer_id", peer)
	p.global_position = pos
	return p

func _run_tests() -> void:
	var ok: bool = true
	var chuck_path: String = "res://scripts/enemies/chargin_chuck.gd"
	var mole_path: String = "res://scripts/enemies/monty_mole.gd"

	# Ground so nothing sinks away during the test.
	var floor_body := StaticBody2D.new()
	var fs := CollisionShape2D.new()
	var fr := RectangleShape2D.new()
	fr.size = Vector2(600.0, 16.0)
	fs.shape = fr
	floor_body.add_child(fs)
	floor_body.position = Vector2(0.0, 198.0)
	root.add_child(floor_body)

	# ================= Chargin' Chuck =================
	var chuck: CharacterBody2D = _make_enemy(chuck_path, {&"variant": "charging"}, Vector2(0.0, 190.0))
	if str(chuck.enemy_type) != "chuck_charging" or int(chuck.max_hp) != 3 or bool(chuck.yoshi_edible):
		print("FAIL: Chuck wrong init (type=", chuck.enemy_type, ", hp=", chuck.max_hp, ")")
		ok = false
	chuck.is_active = true

	# 3-HP tank: stomps go 3 -> 2 -> 1 -> 0 with hurt_stunned on hits 1 & 2.
	var stuns: Array[int] = []
	var defeats: Array = [0]
	chuck.hurt_stunned.connect(func(remaining: int) -> void: stuns.append(remaining))
	chuck.defeated.connect(func(_p: int, _s: String, _pts: int, _u: bool) -> void: defeats[0] += 1)

	var r1: Dictionary = chuck.apply_hit("stomp")
	if str(r1.get("result", "")) != "damaged" or int(chuck.hp) != 2 \
			or stuns.size() != 1 or int(stuns[0]) != 2 or float(chuck.stun_timer) <= 0.0:
		print("FAIL: Chuck hit 1 wrong (result=", r1, ", hp=", chuck.hp, ", stuns=", stuns, ")")
		ok = false
	var x_after_stun: float = chuck.global_position.x
	for _i in range(10):
		chuck.step_chuck(1.0 / 60.0, [])
	if absf(chuck.velocity.x) > 0.001 or chuck.global_position.x != x_after_stun \
			or float(chuck.stun_timer) >= 0.6:
		print("FAIL: stunned Chuck should be frozen (vx=", chuck.velocity.x, ", stun=", chuck.stun_timer, ")")
		ok = false

	var r2: Dictionary = chuck.apply_hit("stomp")
	if str(r2.get("result", "")) != "damaged" or int(chuck.hp) != 1 \
			or stuns.size() != 2 or int(stuns[1]) != 1:
		print("FAIL: Chuck hit 2 wrong (result=", r2, ", hp=", chuck.hp, ", stuns=", stuns, ")")
		ok = false
	var r3: Dictionary = chuck.apply_hit("stomp")
	if str(r3.get("result", "")) != "defeated" or not chuck.is_defeated or defeats[0] != 1:
		print("FAIL: Chuck should die on the 3rd stomp (result=", r3, ")")
		ok = false

	# Star = instant defeat even from full HP.
	var chuck_star: CharacterBody2D = _make_enemy(chuck_path, {&"variant": "clapping"}, Vector2(-100.0, 190.0))
	chuck_star.is_active = true
	var rs: Dictionary = chuck_star.apply_hit("star")
	if str(rs.get("result", "")) != "defeated" or int(chuck_star.hp) != 0:
		print("FAIL: star should one-shot Chuck (result=", rs, ", hp=", chuck_star.hp, ")")
		ok = false

	# Fire takes 3 hits against a 3-HP Chuck.
	var chuck_fire: CharacterBody2D = _make_enemy(chuck_path, {&"variant": "charging"}, Vector2(100.0, 190.0))
	chuck_fire.is_active = true
	var fire_results: Array[String] = []
	for _i in range(3):
		var rf: Dictionary = chuck_fire.apply_hit("fire")
		fire_results.append(str(rf.get("result", "")))
	if fire_results[0] != "damaged" or fire_results[1] != "damaged" \
			or fire_results[2] != "defeated":
		print("FAIL: fire should take 3 hits on Chuck (results=", fire_results, ")")
		ok = false

	# Pitchin' Chuck lobs baseballs every THROW_INTERVAL.
	var chuck_pitch: CharacterBody2D = _make_enemy(chuck_path, {&"variant": "pitchin"}, Vector2(0.0, 190.0))
	if str(chuck_pitch.enemy_type) != "chuck_pitchin":
		print("FAIL: Pitchin' Chuck wrong type (type=", chuck_pitch.enemy_type, ")")
		ok = false
	chuck_pitch.is_active = true
	var throws: Array[Array] = []
	chuck_pitch.projectile_thrown.connect(func(kind: String, vel: Vector2) -> void: throws.append([kind, vel]))
	for _i in range(80):
		chuck_pitch.step_chuck(1.0 / 60.0, [])
	if throws.size() != 0:
		print("FAIL: Chuck threw before THROW_INTERVAL elapsed (throws=", throws.size(), ")")
		ok = false
	for _i in range(20):
		chuck_pitch.step_chuck(1.0 / 60.0, [])
	if throws.size() < 1:
		print("FAIL: Pitchin' Chuck never threw a baseball after THROW_INTERVAL")
		ok = false
	else:
		var ev: Array = throws[0]
		if str(ev[0]) != "baseball" or absf(float(ev[1].y)) > 0.001 \
				or absf(float(ev[1].x)) - 180.0 > 0.001:
			print("FAIL: baseball projectile wrong (kind=", ev[0], ", vel=", ev[1], ")")
			ok = false

	# Charging Chuck runs toward the player.
	var chuck_charge: CharacterBody2D = _make_enemy(chuck_path, {&"variant": "charging"}, Vector2(0.0, 190.0))
	chuck_charge.is_active = true
	var charge_player := _make_player(4, Vector2(60.0, 190.0))
	for _i in range(30):
		chuck_charge.step_chuck(1.0 / 60.0, [charge_player])
	if chuck_charge.facing != 1 or absf(chuck_charge.velocity.x - 115.0) > 0.001:
		print("FAIL: charging Chuck should run right at 115 px/s (facing=", chuck_charge.facing, ", vx=", chuck_charge.velocity.x, ")")
		ok = false

	# ================= Monty Mole =================
	var mole: CharacterBody2D = _make_enemy(mole_path, {}, Vector2(0.0, 190.0))

	if str(mole.enemy_type) != "monty_mole" or str(mole.state) != "burrowed" \
			or int(mole.collision_layer) != 0:
		print("FAIL: Monty Mole wrong burrow init (state=", mole.state, ", layer=", mole.collision_layer, ")")
		ok = false
	mole.is_active = true
	var mole_pos: float = mole.global_position.y

	var far_mole := _make_player(8, Vector2(600.0, 190.0))
	for _i in range(30):
		mole.step_mole(1.0 / 60.0, [far_mole])
	if str(mole.state) != "burrowed" or int(mole.collision_layer) != 0:
		print("FAIL: Monty Mole burst out for a far-away player (state=", mole.state, ")")
		ok = false

	var near_mole := _make_player(9, Vector2(mole.global_position.x + 80.0, mole_pos))
	var emerged_hits: Array[int] = [0]
	mole.emerged.connect(func() -> void: emerged_hits[0] += 1)
	mole.step_mole(1.0 / 60.0, [near_mole])
	if str(mole.state) != "chasing" or int(mole.collision_layer) != 8 \
			or mole.velocity.y >= 0.0 or emerged_hits[0] != 1:
		print("FAIL: Monty Mole burst-out wrong (state=", mole.state, ", layer=", mole.collision_layer,
				", vy=", mole.velocity.y, ", emerged=", emerged_hits[0], ")")
		ok = false

	var x_before_chase: float = mole.global_position.x
	for _i in range(60):
		mole.step_mole(1.0 / 60.0, [near_mole])
	if mole.velocity.x <= 0.0 or mole.global_position.x <= x_before_chase:
		print("FAIL: Monty Mole did not chase the player rightward (x=", mole.global_position.x, ", vx=", mole.velocity.x, ")")
		ok = false

	if ok:
		print("PASS: M40")
	else:
		print("FAIL: M40 assertions failed")
	quit(0 if ok else 1)