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

func _make_player(at: Vector2) -> CharacterBody2D:
	var p := CharacterBody2D.new()
	p.global_position = at
	root.add_child(p)
	return p

func _run_tests() -> void:
	var ok: bool = true
	var dt: float = 1.0 / 60.0
	var piranha_script: String = "res://scripts/enemies/piranha_plant.gd"
	var muncher_script: String = "res://scripts/enemies/muncher.gd"

	# --- Classic Piranha: stomp blocked, fire defeats; waits while player is on pipe ---
	var classic := _make_enemy(piranha_script, {&"variant": "classic"})
	classic.global_position = Vector2(0.0, 300.0)
	classic.base_pos = Vector2(0.0, 300.0)
	classic.is_active = true
	var player := _make_player(Vector2(2.0, 290.0))  # standing right on the pipe!
	var players: Array = [player]

	if classic.enemy_type != "piranha_classic" or not classic.can_spin_stomp \
			or classic.can_stomp:
		print("FAIL: Classic piranha setup wrong (type=", classic.enemy_type,
				", can_stomp=", classic.can_stomp, ")")
		ok = false

	if not classic.is_player_blocking_pipe(players):
		print("FAIL: player on pipe should block the piranha plant")
		ok = false
	for _i in range(120):  # 2 seconds with a player camping the pipe
		classic.step_piranha(dt, players)
	if str(classic.phase) != "hidden":
		print("FAIL: classic piranha emerged despite player blocking: ", classic.phase)
		ok = false

	player.global_position = Vector2(120.0, 300.0)  # player walks away!
	var frames_to_exposed: int = 0
	while str(classic.phase) != "exposed" and frames_to_exposed < 600:
		classic.step_piranha(dt, players)
		frames_to_exposed += 1
	if str(classic.phase) != "exposed":
		print("FAIL: classic piranha never emerged once player left (phase=", classic.phase, ")")
		ok = false

	var rs: Dictionary = classic.apply_hit("stomp")
	if str(rs.get("result", "")) != "blocked":
		print("FAIL: stomp should bounce off a piranha plant: ", rs)
		ok = false
	var rf: Dictionary = classic.apply_hit("fire")
	if str(rf.get("result", "")) != "defeated" or not bool(classic.is_defeated):
		print("FAIL: fire should defeat a piranha plant: ", rf)
		ok = false

	# --- Venus Fire Piranha spits an aimed fireball when exposed ---
	var venus := _make_enemy(piranha_script, {&"variant": "venus_fire"})
	venus.global_position = Vector2(400.0, 300.0)
	venus.base_pos = Vector2(400.0, 300.0)
	venus.is_active = true
	var vplayer := _make_player(Vector2(520.0, 260.0))  # up-right of the pipe
	var fired: Array[int] = [0]
	var fired_dirs: Array[Vector2] = []
	venus.fireball_spat.connect(func(target_dir: Vector2) -> void:
		fired[0] += 1
		fired_dirs.append(target_dir))
	for _i in range(600):
		if fired[0] >= 1:
			break
		venus.step_piranha(dt, [vplayer])
	if fired[0] != 1 or str(venus.phase) != "exposed":
		print("FAIL: Venus fire piranha did not spit when exposed (count=", fired[0],
				", phase=", venus.phase, ")")
		ok = false
	elif fired_dirs.size() == 1 and absf(fired_dirs[0].length() - 1.0) > 0.01 \
			and fired_dirs[0] != Vector2(-1.0, -0.3).normalized():
		print("FAIL: fireball dir not normalized: ", fired_dirs[0])
		ok = false
	elif fired_dirs.size() == 1 and vplayer.global_position.x > venus.base_pos.x \
			and fired_dirs[0].x < 0.0:
		print("FAIL: fireball aimed away from player: ", fired_dirs[0])
		ok = false

	# --- Jumping Piranha launches upward and returns to hidden ---
	var jumper := _make_enemy(piranha_script, {&"variant": "jumping"})
	jumper.global_position = Vector2(800.0, 300.0)
	jumper.base_pos = Vector2(800.0, 300.0)
	jumper.is_active = true
	var min_y: float = jumper.global_position.y
	var reached_air: bool = false
	var returned_hidden: bool = false
	for _i in range(600):
		if str(jumper.phase) == "jumping_air":
			reached_air = true
		min_y = minf(min_y, jumper.global_position.y)
		if reached_air and str(jumper.phase) == "hidden" \
				and absf(jumper.global_position.y - jumper.base_pos.y) < 0.5:
			returned_hidden = true
			break
		jumper.step_piranha(dt, [])
	if not reached_air or min_y > jumper.base_pos.y - 20.0:
		print("FAIL: jumping piranha never launched upward (min_y=", min_y, ")")
		ok = false
	elif not returned_hidden:
		print("FAIL: jumping piranha never returned to hidden at base_pos.y")
		ok = false

	# --- Muncher blocks ALL damage sources and lives on the Hazard layer ---
	var muncher := _make_enemy(muncher_script, {})
	if muncher.enemy_type != "muncher" or muncher.collision_layer != 32:
		print("FAIL: muncher setup wrong (type=", muncher.enemy_type,
				", layer=", muncher.collision_layer, ")")
		ok = false
	for source in ["stomp", "fire", "cape", "shell", "star", "yoshi_eat"]:
		var rm: Dictionary = muncher.apply_hit(source)
		if str(rm.get("result", "")) != "blocked" or bool(muncher.is_defeated):
			print("FAIL: muncher took damage from '", source, "': ", rm)
			ok = false

	if ok:
		print("PASS: M38")
		quit(0)
	else:
		print("FAIL: M38")
		quit(1)