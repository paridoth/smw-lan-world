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

func _make_enemy(script_path: String, variant: String, pos: Vector2) -> CharacterBody2D:
	var e := CharacterBody2D.new()
	e.set_script(load(script_path))
	e.set("variant", variant)
	e.global_position = pos
	root.add_child(e)
	e.set("spawn_origin", pos)
	e.set("is_active", true)
	return e

func _make_player(pos: Vector2) -> CharacterBody2D:
	var p := CharacterBody2D.new()
	var s := GDScript.new()
	s.source_code = "extends CharacterBody2D\nvar peer_id: int = 1\nvar is_dead: bool = false\n"
	s.reload()
	p.set_script(s)
	root.add_child(p)
	p.global_position = pos
	return p

func _make_floor(center: Vector2, size: Vector2) -> StaticBody2D:
	var f := StaticBody2D.new()
	f.collision_layer = 1
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	shape.position = center
	f.add_child(shape)
	root.add_child(f)
	return f

func _run_tests() -> void:
	var ok: bool = true
	var path: String = "res://scripts/enemies/castle_enemy.gd"
	var dt: float = 1.0 / 60.0

	# ================= Thwomp slam & rise =================
	var tw_pos := Vector2(200.0, -80.0)
	var thwomp: CharacterBody2D = _make_enemy(path, "thwomp", tw_pos)
	if str(thwomp.enemy_type) != "castle_thwomp":
		print("FAIL: thwomp enemy_type = ", thwomp.enemy_type)
		ok = false
	if bool(thwomp.can_stomp) or not bool(thwomp.fire_immune) \
			or not bool(thwomp.cape_immune) or not bool(thwomp.shell_immune) \
			or bool(thwomp.yoshi_edible):
		print("FAIL: thwomp damage flags wrong")
		ok = false
	_make_floor(Vector2(0.0, 58.0), Vector2(640.0, 16.0))
	var tw_player := _make_player(Vector2(tw_pos.x + 20.0, tw_pos.y + 60.0))
	var slam_flags: Array = [false]
	thwomp.slammed_ground.connect(func() -> void: slam_flags[0] = true)
	# Player below triggers the slam; run until resting then rising back home.
	var phases_seen: Dictionary = {}
	for i in range(360):
		thwomp.call("step_castle_enemy", dt, [tw_player])
		phases_seen[str(thwomp.get("state"))] = true
		if bool(slam_flags[0]) and str(thwomp.get("state")) == "rising":
			break
	if not bool(slam_flags[0]):
		print("FAIL: thwomp never slammed (state=", thwomp.get("state"), ")")
		ok = false
	if not phases_seen.has("resting"):
		print("FAIL: thwomp never entered resting state")
		ok = false
	# Let it rise fully back to home_y.
	for i in range(240):
		thwomp.call("step_castle_enemy", dt, [])
	if str(thwomp.get("state")) != "idle" or absf(thwomp.global_position.y - tw_pos.y) > 1.0:
		print("FAIL: thwomp did not return to home (state=", thwomp.get("state"), ", y=", thwomp.global_position.y, ")")
		ok = false

	# ================= Dry Bones crumble & reform =================
	var bones: CharacterBody2D = _make_enemy(path, "dry_bones", Vector2(-300.0, 0.0))
	if str(bones.enemy_type) != "castle_dry_bones" or not bool(bones.fire_immune):
		print("FAIL: dry bones setup wrong")
		ok = false
	var bone_flags: Array = [false, false]  # [crumbled, reformed]
	bones.crumbled.connect(func() -> void: bone_flags[0] = true)
	bones.reformed.connect(func() -> void: bone_flags[1] = true)
	var bres: Dictionary = bones.call("apply_hit", "stomp", 1, 0)
	if str(bres["result"]) != "crumbled" or int(bres["points"]) != 100 \
			or bool(bres["is_1up"]) or not bool(bone_flags[0]) \
			or str(bones.get("state")) != "crumbled" or int(bones.collision_layer) != 0:
		print("FAIL: dry bones did not crumble on stomp (result=", bres, ", layer=", bones.collision_layer, ")")
		ok = false
	for i in range(int(3.6 * 60)):
		bones.call("step_castle_enemy", dt, [])
	if str(bones.get("state")) != "walking" or int(bones.collision_layer) != 8 \
			or not bool(bone_flags[1]):
		print("FAIL: dry bones did not reform (state=", bones.get("state"), ", layer=", bones.collision_layer, ")")
		ok = false
	# Star defeat is permanent for Dry Bones.
	var sres: Dictionary = bones.call("apply_hit", "star", 1, 0)
	if str(sres["result"]) != "defeated" or not bool(bones.is_defeated):
		print("FAIL: star did not permanently defeat dry bones")
		ok = false

	# ================= Bony Beetle spike block =================
	var bony: CharacterBody2D = _make_enemy(path, "bony_beetle", Vector2(400.0, 0.0))
	if str(bony.enemy_type) != "castle_bony_beetle":
		print("FAIL: bony beetle enemy_type = ", bony.enemy_type)
		ok = false
	bony.set("spikes_out", true)
	var brres: Dictionary = bony.call("apply_hit", "stomp", 1, 0)
	if str(brres["result"]) != "blocked" or int(brres["points"]) != 0 \
			or bool(brres["is_1up"]):
		print("FAIL: spiked bony beetle did not block stomp (result=", brres, ")")
		ok = false
	bony.set("spikes_out", false)
	var bnres: Dictionary = bony.call("apply_hit", "stomp", 1, 0)
	if str(bnres["result"]) != "defeated":
		print("FAIL: un-spiked bony beetle should be defeatable by stomp")
		ok = false

	# ================= CastleHazard firebar =================
	var hpath: String = "res://scripts/world/castle_hazard.gd"
	var hz := Node2D.new()
	hz.set_script(load(hpath))
	root.add_child(hz)
	hz.global_position = Vector2(0.0, 0.0)
	hz.set("hazard_type", "firebar")
	hz.set("length_radius", 64.0)
	hz.set("angle", 0.0)
	var tip0: Vector2 = hz.call("get_tip_world_pos")
	if tip0.distance_to(Vector2(64.0, 0.0)) > 1.0:
		print("FAIL: firebar initial tip wrong: ", tip0)
		ok = false
	for i in range(30):
		hz.call("step_hazard", dt)
	var tip1: Vector2 = hz.call("get_tip_world_pos")
	if absf(tip1.length() - 64.0) > 1.0 or tip1.distance_to(Vector2(64.0, 0.0)) < 5.0:
		print("FAIL: firebar tip not rotating at radius (tip=", tip1, ")")
		ok = false

	# ================= CastleHazard podoboo leap =================
	var pd := Node2D.new()
	pd.set_script(load(hpath))
	root.add_child(pd)
	pd.global_position = Vector2(500.0, 100.0)
	pd.set("hazard_type", "podoboo")
	pd.set("leap_vel_y", -340.0)
	pd.set("leap_gravity", 520.0)
	var saw_leap: bool = false
	var returned: bool = false
	for i in range(180):
		pd.call("step_hazard", dt)
		var off := float(pd.get("podoboo_offset_y"))
		if off < -40.0:
			saw_leap = true
		if saw_leap and is_equal_approx(off, 0.0):
			returned = true
			break
	if not saw_leap or not returned:
		print("FAIL: podoboo did not leap and return (saw_leap=", saw_leap, ", returned=", returned, ")")
		ok = false

	if ok:
		print("PASS: M43")
		quit(0)
	else:
		print("FAIL: M43")
		quit(1)