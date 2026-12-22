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

func _make_ghost(script_path: String, variant: String, pos: Vector2) -> CharacterBody2D:
	var e := CharacterBody2D.new()
	e.set_script(load(script_path))
	e.set("variant", variant)
	root.add_child(e)
	e.global_position = pos
	e.set("spawn_origin", pos)
	e.is_active = true
	return e

func _make_player(peer: int, facing: int, pos: Vector2) -> CharacterBody2D:
	var p := CharacterBody2D.new()
	var s := GDScript.new()
	s.source_code = "extends CharacterBody2D\nvar peer_id: int = 1\nvar is_dead: bool = false\nvar facing: int = -1\n"
	s.reload()
	p.set_script(s)
	root.add_child(p)
	p.set("peer_id", peer)
	p.set("facing", facing)
	p.global_position = pos
	return p

func _run_tests() -> void:
	var ok: bool = true
	var path: String = "res://scripts/enemies/ghost_enemy.gd"

	# ================= Multi-Player Gaze Boo =================
	var boo_pos := Vector2(100.0, 0.0)
	var boo: CharacterBody2D = _make_ghost(path, "boo", boo_pos)
	if str(boo.enemy_type) != "ghost_boo":
		print("FAIL: boo enemy_type = ", boo.enemy_type)
		ok = false
	var p1 := _make_player(1, -1, Vector2(40.0, 0.0))   # left of Boo, facing away (-1)
	var p2 := _make_player(2, -1, Vector2(200.0, 0.0))  # right of Boo, facing TOWARD Boo (-1)
	if not boo.call("is_watched_by_any_player", [p1, p2]):
		print("FAIL: P2 watching Boo from the right was not detected")
		ok = false
	for i in range(30):
		boo.call("step_ghost", 1.0 / 60.0, [p1, p2])
	if not bool(boo.is_shy) or boo.global_position != boo_pos:
		print("FAIL: Boo did not freeze while watched (shy=", boo.is_shy, ", pos=", boo.global_position, ")")
		ok = false

	# P2 turns away -> both players look away -> Boo creeps toward nearest player.
	p2.set("facing", 1)
	if boo.call("is_watched_by_any_player", [p1, p2]):
		print("FAIL: Boo still watched after P2 turned away")
		ok = false
	for i in range(30):
		boo.call("step_ghost", 1.0 / 60.0, [p1, p2])
	if bool(boo.is_shy) or boo.global_position.distance_to(boo_pos) < 4.0:
		print("FAIL: Boo did not creep after unwatched (shy=", boo.is_shy, ", pos=", boo.global_position, ")")
		ok = false
	if boo.global_position.x >= boo_pos.x:
		print("FAIL: Boo crept away from nearest player (P1 at x=40)")
		ok = false

	# ================= Big Boo chase speed (slower) =================
	var big: CharacterBody2D = _make_ghost(path, "big_boo", Vector2(300.0, 0.0))
	if str(big.enemy_type) != "ghost_big_boo":
		print("FAIL: big boo enemy_type = ", big.enemy_type)
		ok = false
	var bp := _make_player(1, 1, Vector2(500.0, 0.0))
	for i in range(6):
		big.call("step_ghost", 1.0 / 60.0, [bp])
	var big_dist: float = big.global_position.distance_to(Vector2(300.0, 0.0))
	if absf(big_dist - 3.6) > 0.5:
		print("FAIL: Big Boo speed wrong (moved ", big_dist, " in 6 frames, expected ~3.6 at 36 px/s)")
		ok = false

	# ================= Ghost immunities =================
	var ghost: CharacterBody2D = _make_ghost(path, "boo", Vector2(0.0, 0.0))
	if bool(ghost.can_stomp) or not bool(ghost.fire_immune) or not bool(ghost.cape_immune) \
			or not bool(ghost.shell_immune) or bool(ghost.star_immune) or not bool(ghost.can_spin_stomp):
		print("FAIL: ghost damage flags wrong")
		ok = false
	var stomp_res: Dictionary = ghost.call("apply_hit", "stomp", 1, 0)
	var fire_res: Dictionary = ghost.call("apply_hit", "fire", 1, 0)
	var shell_res: Dictionary = ghost.call("apply_hit", "shell", 1, 0)
	if str(stomp_res["result"]) != "blocked" or str(fire_res["result"]) != "blocked" \
			or str(shell_res["result"]) != "blocked" or bool(ghost.is_defeated):
		print("FAIL: ghost not immune to stomp/fire/shell")
		ok = false
	if not bool(ghost.can_spin_stomp):
		print("FAIL: ghost should allow safe SMW spin-jump bounce (can_spin_stomp)")
		ok = false
	var star_ghost: CharacterBody2D = _make_ghost(path, "boo", Vector2(-40.0, 0.0))
	var star_res: Dictionary = star_ghost.call("apply_hit", "star", 1, 0)
	if str(star_res["result"]) != "defeated" or not bool(star_ghost.is_defeated):
		print("FAIL: star did not defeat ghost (result=", star_res.get("result"), ")")
		ok = false

	# ================= Eerie =================
	var eerie: CharacterBody2D = _make_ghost(path, "eerie", Vector2(-100.0, -50.0))
	if str(eerie.enemy_type) != "ghost_eerie":
		print("FAIL: eerie enemy_type = ", eerie.enemy_type)
		ok = false
	eerie.set("facing", 1)
	for i in range(60):
		eerie.call("step_ghost", 1.0 / 60.0, [])
	if eerie.global_position.x - (-100.0) < 50.0:
		print("FAIL: Eerie did not move horizontally (x=", eerie.global_position.x, ")")
		ok = false
	var saw_positive: bool = false
	var saw_negative: bool = false
	for i in range(60):
		eerie.call("step_ghost", 1.0 / 60.0, [])
		var vy := float(eerie.velocity.y)
		if vy > 5.0:
			saw_positive = true
		elif vy < -5.0:
			saw_negative = true
	if not saw_positive or not saw_negative:
		print("FAIL: Eerie had no vertical wave component")
		ok = false

	# ================= Boo Ring orbit =================
	var center := Vector2(400.0, -100.0)
	var ring: CharacterBody2D = _make_ghost(path, "boo_ring", center + Vector2(64.0, 0.0))
	if str(ring.enemy_type) != "ghost_boo_ring":
		print("FAIL: boo_ring enemy_type = ", ring.enemy_type)
		ok = false
	ring.set("ring_center", center)
	for i in range(120):
		ring.call("step_ghost", 1.0 / 60.0, [])
	var orbit_dist: float = ring.global_position.distance_to(center)
	if absf(orbit_dist - 64.0) > 1.0:
		print("FAIL: Boo Ring not orbiting at RING_RADIUS (dist=", orbit_dist, ")")
		ok = false

	if ok:
		print("PASS: M42")
		quit(0)
	else:
		print("FAIL: M42")
		quit(1)