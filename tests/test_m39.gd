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
	var beetle_script: String = "res://scripts/enemies/spiny_beetle.gd"
	var lakitu_script: String = "res://scripts/enemies/lakitu.gd"
	var swooper_script: String = "res://scripts/enemies/swooper.gd"

	# ================= Spiny & Buzzy Beetle =================
	var spiny: CharacterBody2D = _make_enemy(beetle_script, {&"variant": "spiny"}, Vector2(0.0, 190.0))
	if bool(spiny.can_stomp) or not bool(spiny.can_spin_stomp) or bool(spiny.fire_immune):
		print("FAIL: Spiny flags wrong (stomp=", spiny.can_stomp, ", spin=", spiny.can_spin_stomp, ")")
		ok = false
	var rs: Dictionary = spiny.apply_hit("stomp")
	if str(rs.get("result", "")) != "blocked" or spiny.is_defeated:
		print("FAIL: Spiny should block normal stomp: ", rs)
		ok = false
	var rf: Dictionary = spiny.apply_hit("fire")
	if str(rf.get("result", "")) != "defeated" or not spiny.is_defeated:
		print("FAIL: fire should defeat Spiny: ", rf)
		ok = false

	var spiny2: CharacterBody2D = _make_enemy(beetle_script, {&"variant": "spiny"}, Vector2(-100.0, 190.0))
	var rspin: Dictionary = spiny2.apply_hit("spin_stomp")
	if str(rspin.get("result", "")) != "defeated" or not spiny2.is_defeated:
		print("FAIL: spin_stomp should defeat Spiny: ", rspin)
		ok = false

	var buzzy: CharacterBody2D = _make_enemy(beetle_script, {&"variant": "buzzy"}, Vector2(100.0, 190.0))
	if not bool(buzzy.can_stomp) or not bool(buzzy.fire_immune):
		print("FAIL: Buzzy flags wrong (stomp=", buzzy.can_stomp, ", fire_immune=", buzzy.fire_immune, ")")
		ok = false
	var rb: Dictionary = buzzy.apply_hit("fire")
	if str(rb.get("result", "")) != "blocked" or buzzy.is_defeated:
		print("FAIL: Buzzy should be fire immune: ", rb)
		ok = false

	var shells_before: int = root.get_child_count()
	var rbs: Dictionary = buzzy.apply_hit("stomp")
	if str(rbs.get("result", "")) != "shelled":
		print("FAIL: stomp on Buzzy should shell it: ", rbs)
		ok = false
	var found_shell: bool = false
	for child in root.get_children():
		if child is CharacterBody2D and child.has_meta("shell_color") \
				and str(child.get_meta("shell_color")) == "buzzy_shell":
			found_shell = true
	if not found_shell or root.get_child_count() <= shells_before:
		print("FAIL: Buzzy stomp did not spawn a 'buzzy_shell' Carryable")
		ok = false

	# Spiny patrol walks and reverses at walls.
	var floor_body := StaticBody2D.new()
	var fs := CollisionShape2D.new()
	var fr := RectangleShape2D.new()
	fr.size = Vector2(400.0, 16.0)
	fs.shape = fr
	floor_body.add_child(fs)
	floor_body.position = Vector2(0.0, 200.0)
	root.add_child(floor_body)
	var wall := StaticBody2D.new()
	var ws := CollisionShape2D.new()
	var wr := RectangleShape2D.new()
	wr.size = Vector2(16.0, 64.0)
	ws.shape = wr
	wall.add_child(ws)
	wall.position = Vector2(60.0, 176.0)
	root.add_child(wall)
	var walker: CharacterBody2D = _make_enemy(beetle_script, {&"variant": "buzzy"}, Vector2(0.0, 192.0))
	walker.facing = 1
	for _i in range(6):
		walker.step_patrol(1.0 / 60.0)
	if walker.velocity.x <= 0.0:
		print("FAIL: beetle patrol should walk right at 44 px/s")
		ok = false
	for _i in range(180):
		walker.step_patrol(1.0 / 60.0)
	if walker.facing != -1:
		print("FAIL: beetle did not reverse at wall (facing=", walker.facing, ", x=", walker.global_position.x, ")")
		ok = false

	# ================= Lakitu & the stealable cloud =================
	var lakitu: CharacterBody2D = _make_enemy(lakitu_script, {}, Vector2(0.0, 60.0))
	if str(lakitu.enemy_type) != "lakitu" or str(lakitu.state) != "riding":
		print("FAIL: Lakitu wrong initial state/type")
		ok = false
	var tosses: Array[int] = [0]
	var cloud_left_hits: Array[Vector2] = []
	var mounted_peers: Array[int] = []
	var expired_hits: Array[int] = [0]
	lakitu.spiny_tossed.connect(func(_p: Vector2) -> void: tosses[0] += 1)
	lakitu.cloud_available.connect(func(p: Vector2) -> void: cloud_left_hits.append(p))
	lakitu.cloud_mounted.connect(func(peer_id: int) -> void: mounted_peers.append(peer_id))
	lakitu.cloud_expired.connect(func() -> void: expired_hits[0] += 1)

	var lakitu_player := _make_player(3, Vector2(200.0, 60.0))
	for _i in range(60):
		lakitu.step_lakitu(1.0 / 60.0, [lakitu_player])
	if lakitu.global_position.x <= 0.0:
		print("FAIL: Lakitu did not hover toward player (x=", lakitu.global_position.x, ")")
		ok = false
	for _i in range(200):
		lakitu.step_lakitu(1.0 / 60.0, [lakitu_player])
	if tosses[0] < 1:
		print("FAIL: Lakitu never tossed a Spiny after ~3.3s (toss_timer=", lakitu.toss_timer, ")")
		ok = false

	var rcl: Dictionary = lakitu.apply_hit("stomp")
	if str(rcl.get("result", "")) != "cloud_left" or int(rcl.get("points", -1)) != 200 \
			or bool(rcl.get("is_1up", true)):
		print("FAIL: defeating Lakitu wrong result: ", rcl)
		ok = false
	if str(lakitu.state) != "cloud_empty" or bool(lakitu.is_defeated) \
			or int(lakitu.collision_layer) != 16 or cloud_left_hits.size() != 1:
		print("FAIL: Lakitu cloud-left state wrong (state=", lakitu.state,
				", defeated=", lakitu.is_defeated, ", layer=", lakitu.collision_layer, ")")
		ok = false

	var flyer := _make_player(7, Vector2(0.0, 60.0))
	if not lakitu.mount_cloud(flyer):
		print("FAIL: mount_cloud() returned false on an empty cloud")
		ok = false
	if str(lakitu.state) != "cloud_ridden" or mounted_peers.size() != 1 or mounted_peers[0] != 7:
		print("FAIL: cloud mount state/signal wrong (state=", lakitu.state, ")")
		ok = false
	var x_before_fly: float = lakitu.global_position.x
	for _i in range(30):
		lakitu.step_lakitu(1.0 / 60.0, [], Vector2(1.0, -0.5))
	if lakitu.global_position.x <= x_before_fly or flyer.global_position != lakitu.global_position:
		print("FAIL: cloud flight did not move rider correctly (x=", lakitu.global_position.x, ")")
		ok = false

	lakitu.cloud_timer = 0.3
	for _i in range(40):
		lakitu.step_lakitu(1.0 / 60.0, [], Vector2.ZERO)
	if str(lakitu.state) != "expired" or not lakitu.is_defeated or expired_hits[0] != 1:
		print("FAIL: cloud did not expire after CLOUD_DURATION (state=", lakitu.state, ")")
		ok = false

	# ================= Swooper =================
	var swooper: CharacterBody2D = _make_enemy(swooper_script, {}, Vector2(0.0, 40.0))
	swooper.is_active = true
	if str(swooper.enemy_type) != "swooper" or str(swooper.state) != "perched":
		print("FAIL: Swooper wrong initial state/type")
		ok = false
	var far_player := _make_player(5, Vector2(600.0, 300.0))
	for _i in range(30):
		swooper.step_swooper(1.0 / 60.0, [far_player])
	if str(swooper.state) != "perched":
		print("FAIL: Swooper dove for a far-away player (state=", swooper.state, ")")
		ok = false

	var near_player := _make_player(6, Vector2(80.0, 160.0))
	swooper.step_swooper(1.0 / 60.0, [near_player])
	if str(swooper.state) != "diving":
		print("FAIL: Swooper did not start diving when player approached below")
		ok = false
	if absf(swooper.target_y - 144.0) > 0.01 or swooper.facing != 1:
		print("FAIL: Swooper dive setup wrong (target_y=", swooper.target_y, ", facing=", swooper.facing, ")")
		ok = false
	var frames_to_glide: int = 0
	while str(swooper.state) == "diving" and frames_to_glide < 600:
		swooper.step_swooper(1.0 / 60.0, [near_player])
		frames_to_glide += 1
	if str(swooper.state) != "gliding":
		print("FAIL: Swooper never reached gliding state")
		ok = false
	var glide_x_before: float = swooper.global_position.x
	swooper.step_swooper(1.0 / 60.0, [near_player])
	if swooper.global_position.x <= glide_x_before or absf(swooper.global_position.y - swooper.target_y) > 0.01:
		print("FAIL: gliding Swooper did not keep moving horizontally (x=", swooper.global_position.x, ")")
		ok = false

	if ok:
		print("PASS: M39")
	else:
		print("FAIL: M39 assertions failed")
	quit(0 if ok else 1)