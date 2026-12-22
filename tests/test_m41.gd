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

func _make_water(script_path: String, variant: String, pos: Vector2) -> CharacterBody2D:
	var e := CharacterBody2D.new()
	e.set_script(load(script_path))
	e.set("variant", variant)
	root.add_child(e)
	e.global_position = pos
	e.set("spawn_origin", pos)
	e.is_active = true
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
	var path: String = "res://scripts/enemies/water_enemy.gd"

	# ================= Cheep-Cheep =================
	var cheep: CharacterBody2D = _make_water(path, "cheep", Vector2(0.0, -100.0))
	if str(cheep.enemy_type) != "water_cheep":
		print("FAIL: cheep enemy_type = ", cheep.enemy_type)
		ok = false
	var start_x: float = cheep.global_position.x
	for i in range(30):
		cheep.call("step_water_enemy", 1.0 / 60.0, [])
	if absf(cheep.global_position.x - start_x) < 20.0:
		print("FAIL: cheep did not swim horizontally (dx=", cheep.global_position.x - start_x, ")")
		ok = false
	if cheep.global_position.y == -100.0:
		print("FAIL: cheep had no sine bob")
		ok = false

	# ================= Blooper =================
	var blooper: CharacterBody2D = _make_water(path, "blooper", Vector2(0.0, -100.0))
	if str(blooper.enemy_type) != "water_blooper":
		print("FAIL: blooper enemy_type = ", blooper.enemy_type)
		ok = false
	var dart_player := _make_player(1, Vector2(60.0, -80.0))
	blooper.set("_blooper_darting", true)  # force dart phase
	var bx_before: float = blooper.global_position.x
	for i in range(10):
		blooper.call("step_water_enemy", 0.1, [dart_player])
	if blooper.global_position.x <= bx_before + 5.0:
		print("FAIL: blooper did not dart toward player")
		ok = false

	# ================= Urchin =================
	var urchin: CharacterBody2D = _make_water(path, "urchin", Vector2(120.0, -60.0))
	if bool(urchin.can_stomp) or bool(urchin.can_spin_stomp) or not bool(urchin.fire_immune):
		print("FAIL: urchin damage flags wrong")
		ok = false
	var stomp_res: Dictionary = urchin.call("apply_hit", "stomp", 1, 0)
	var spin_res: Dictionary = urchin.call("apply_hit", "spin_stomp", 1, 0)
	var fire_res: Dictionary = urchin.call("apply_hit", "fire", 1, 0)
	if str(stomp_res["result"]) != "blocked" or str(spin_res["result"]) != "blocked" or str(fire_res["result"]) != "blocked":
		print("FAIL: urchin not immune to stomp/spin_stomp/fire")
		ok = false
	var uy0: float = urchin.global_position.x
	for i in range(20):
		urchin.call("step_water_enemy", 1.0 / 60.0, [])
	if absf(urchin.global_position.x - uy0) < 4.0:
		print("FAIL: urchin did not oscillate")
		ok = false

	# ================= Rip Van Fish =================
	var rvf: CharacterBody2D = _make_water(path, "rip_van_fish", Vector2(0.0, -150.0))
	var woke_count: Array[int] = [0]
	rvf.connect("woken_up", func() -> void: woke_count[0] += 1)
	if str(rvf.enemy_type) != "water_rip_van_fish":
		print("FAIL: rip van fish enemy_type = ", rvf.enemy_type)
		ok = false
	var rvf_player := _make_player(2, Vector2(200.0, -150.0))  # 200px away: asleep
	for i in range(30):
		rvf.call("step_water_enemy", 1.0 / 60.0, [rvf_player])
	if bool(rvf.is_awake) or woke_count[0] != 0 or rvf.global_position.x != 0.0:
		print("FAIL: rip van fish not asleep at 200px (awake=", rvf.is_awake, ", wakes=", woke_count[0], ")")
		ok = false
	rvf_player.global_position = Vector2(80.0, -150.0)  # within wake_radius (96)
	for i in range(3):
		rvf.call("step_water_enemy", 1.0 / 60.0, [rvf_player])
	if not bool(rvf.is_awake) or woke_count[0] != 1:
		print("FAIL: rip van fish did not wake (awake=", rvf.is_awake, ", wakes=", woke_count[0], ")")
		ok = false
	for i in range(90):
		rvf.call("step_water_enemy", 1.0 / 60.0, [rvf_player])
	if rvf.global_position.distance_to(Vector2(80.0, -150.0)) > 40.0:
		print("FAIL: rip van fish did not chase (pos=", rvf.global_position, ")")
		ok = false

	# ================= Torpedo Ted =================
	var ted: CharacterBody2D = _make_water(path, "torpedo_ted", Vector2(-200.0, -120.0))
	ted.set("facing", 1)
	if str(ted.enemy_type) != "water_torpedo_ted" or bool(ted.can_stomp) or not bool(ted.fire_immune):
		print("FAIL: torpedo ted init wrong")
		ok = false
	for i in range(40):
		ted.call("step_water_enemy", 1.0 / 60.0, [])
	if absf(float(ted.velocity.x)) < 120.0:
		print("FAIL: torpedo ted too slow (vx=", ted.velocity.x, ")")
		ok = false
	var ted_fire: Dictionary = ted.call("apply_hit", "fire", 1, 0)
	var ted_stomp: Dictionary = ted.call("apply_hit", "stomp", 1, 0)
	if str(ted_fire["result"]) != "blocked" or str(ted_stomp["result"]) != "blocked":
		print("FAIL: torpedo ted not immune to fire/stomp")
		ok = false

	if ok:
		print("PASS: M41")
		quit(0)
	else:
		print("FAIL: M41")
		quit(1)