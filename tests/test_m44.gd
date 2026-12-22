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
	if "variant" in e:
		e.set("variant", variant)
	root.add_child(e)
	e.global_position = pos
	e.set("spawn_origin", pos)
	e.set("is_active", true)
	return e

func _make_player(pos: Vector2, dead: bool = false) -> CharacterBody2D:
	var p := CharacterBody2D.new()
	var s := GDScript.new()
	s.source_code = "extends CharacterBody2D\nvar peer_id: int = 1\nvar is_dead: bool = false\n"
	s.reload()
	p.set_script(s)
	root.add_child(p)
	p.global_position = pos
	p.set("is_dead", dead)
	return p

func _run_tests() -> void:
	var ok: bool = true
	var bill_path: String = "res://scripts/enemies/bullet_bill.gd"
	var wig_path: String = "res://scripts/enemies/wiggler.gd"
	var dt: float = 1.0 / 60.0

	# ================= Bullet Bill: straight flight at 140 px/s =================
	var bill: CharacterBody2D = _make_enemy(bill_path, "bullet", Vector2(300.0, -80.0))
	if str(bill.enemy_type) != "bill_bullet":
		print("FAIL: bullet enemy_type = ", bill.enemy_type)
		ok = false
	if not bool(bill.fire_immune):
		print("FAIL: Bullet Bill should be fire_immune")
		ok = false
	if not bool(bill.yoshi_edible):
		print("FAIL: Bullet Bill should be yoshi_edible")
		ok = false
	if not bool(bill.can_stomp) or not bool(bill.can_spin_stomp):
		print("FAIL: Bullet Bill should be stompable")
		ok = false
	var x_before: float = bill.global_position.x
	for i in range(60):  # one second of flight
		bill.call("step_bill", dt)
	var moved: float = absf(bill.global_position.x - x_before)
	if absf(moved - 140.0) > 1.0:
		print("FAIL: Bullet Bill moved %.2f px in 1s (expected ~140)" % moved)
		ok = false
	bill.free()

	# ================= Banzai Bill: huge, slower, NOT yoshi_edible =================
	var banzai: CharacterBody2D = _make_enemy(bill_path, "banzai", Vector2(300.0, -80.0))
	if str(banzai.enemy_type) != "bill_banzai":
		print("FAIL: banzai enemy_type = ", banzai.enemy_type)
		ok = false
	if bool(banzai.yoshi_edible):
		print("FAIL: Banzai Bill should NOT be yoshi_edible")
		ok = false
	if absf(float(banzai.travel_speed) - 115.0) > 0.01:
		print("FAIL: Banzai travel_speed = ", banzai.travel_speed)
		ok = false
	banzai.free()

	# ================= Blaster proximity pause =================
	var blaster_pos := Vector2(400.0, -100.0)
	var near_player := _make_player(blaster_pos + Vector2(12.0, 0.0))
	var far_player := _make_player(blaster_pos + Vector2(100.0, 0.0))
	var dead_player := _make_player(blaster_pos + Vector2(12.0, 0.0), true)
	if BulletBillTestHelper.should_blaster_fire(bill_path, blaster_pos, [near_player]):
		print("FAIL: blaster should NOT fire with a player 12px away")
		ok = false
	if not BulletBillTestHelper.should_blaster_fire(bill_path, blaster_pos, [far_player]):
		print("FAIL: blaster should fire when player is 100px away")
		ok = false
	if not BulletBillTestHelper.should_blaster_fire(bill_path, blaster_pos, [dead_player]):
		print("FAIL: dead player should not pause the blaster")
		ok = false
	near_player.free()
	far_player.free()
	dead_player.free()

	# ================= Wiggler: calm -> stomp enrages -> star defeats ==========
	var wig: CharacterBody2D = _make_enemy(wig_path, "", Vector2(200.0, -80.0))
	if str(wig.enemy_type) != "wiggler":
		print("FAIL: wiggler enemy_type = ", wig.enemy_type)
		ok = false
	if bool(wig.get("is_enraged")):
		print("FAIL: Wiggler should start calm")
		ok = false
	var hits: Array = []
	wig.defeated.connect(func(_pid: int, _src: String, _pts: int, _oneup: bool) -> void: hits.append("defeated"))

	# Calm speed is 40 px/s.
	wig.facing = 1
	var wx_before: float = wig.global_position.x
	for i in range(60):
		wig.call("step_wiggler", dt)
	var calm_moved: float = wig.global_position.x - wx_before
	if absf(calm_moved - 40.0) > 2.0:
		print("FAIL: calm Wiggler moved %.2f px in 1s (expected ~40)" % calm_moved)
		ok = false

	# Stomp -> enraged, not defeated.
	var stomp_result: Dictionary = wig.call("apply_hit", "stomp")
	if str(stomp_result.get("result")) != "enraged" or int(stomp_result.get("points")) != 100 \
			or bool(stomp_result.get("is_1up")):
		print("FAIL: stomp result wrong: ", stomp_result)
		ok = false
	if not bool(wig.get("is_enraged")) or bool(wig.is_defeated):
		print("FAIL: Wiggler should be enraged and alive after stomp")
		ok = false

	# Enraged speed jumps to 118 px/s and chases the player.
	var chase_target := _make_player(Vector2(400.0, -80.0))
	wig.call("step_wiggler", dt, [chase_target])
	if wig.facing != 1:
		print("FAIL: enraged Wiggler should face the player to the right (facing=", wig.facing, ")")
		ok = false
	var er_before: float = wig.global_position.x
	for i in range(60):
		wig.call("step_wiggler", dt, [chase_target])
	var enraged_moved: float = wig.global_position.x - er_before
	if absf(enraged_moved - 118.0) > 4.0:
		print("FAIL: enraged Wiggler moved %.2f px in ~1s (expected ~118)" % enraged_moved)
		ok = false

	# Star defeats it.
	var star_result: Dictionary = wig.call("apply_hit", "star")
	if str(star_result.get("result")) != "defeated" or not bool(wig.is_defeated) or hits.size() != 1:
		print("FAIL: star should defeat Wiggler (result=", star_result, ")")
		ok = false

	wig.free()
	chase_target.free()

	if ok:
		print("PASS: M44")
		quit(0)
	else:
		quit(1)

## Static helper mirroring BulletBill.should_blaster_fire without typed refs.
class BulletBillTestHelper:
	static func should_blaster_fire(script_path: String, blaster_pos: Vector2, players: Array) -> bool:
		var script: GDScript = load(script_path)
		return bool(script.call("should_blaster_fire", blaster_pos, players))