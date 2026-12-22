extends SceneTree

## M77 — Co-op Synergies. Verifies:
##   - 3-player Totem Stack builds 1 -> 2 -> 3, rejects a 4th rider (MAX_STACK_HEIGHT == 3)
##   - sync_stack_positions aligns riders exactly STACK_OFFSET_Y above carriers
##   - Mid-Air Partner Throw Boost detaches the top rider and launches them
##   - Dual-Stomp Shockwave triggers on simultaneous nearby pounds, spares distant stomp

const CoopSynergyManagerScript := preload("res://scripts/party/coop_synergy_manager.gd")


class MockEnemy extends Node2D:
	var stomps: int = 0

	func take_stomp() -> void:
		stomps += 1


var _ran: bool = false
var _frames: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

# Frame-2 runner: let autoloads settle before exercising the synergy manager.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M77")
			quit(0)
		else:
			push_error("M77 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	var mgr := CoopSynergyManagerScript.new()
	root.add_child(mgr)

	# --- Mock players (peer IDs 1..4) ----------------------------------
	var players: Dictionary = {}
	for peer_id in range(1, 5):
		var p := CharacterBody2D.new()
		p.name = "Player%d" % peer_id
		p.position = Vector2(64.0 * peer_id, 288.0)
		root.add_child(p)
		players[peer_id] = p

	# --- Signal captures -------------------------------------------------
	var stack_events: Array = []
	var throw_events: Array = []
	var shock_events: Array = []
	mgr.totem_stack_changed.connect(func(base_id, ids): stack_events.append([base_id, ids]))
	mgr.partner_thrown.connect(func(t, r, v): throw_events.append([t, r, v]))
	mgr.dual_stomp_shockwave.connect(func(c, r, peers, hits): shock_events.append([c, r, peers, hits]))

	# --- Totem Stack: 1 -> 2 -> 3 --------------------------------------
	_check(mgr.try_stack_player(2, 1), "player 2 stacks on player 1")
	_check(mgr.get_carrier_of(2) == 1, "carrier of 2 is 1")
	_check(mgr.try_stack_player(3, 2), "player 3 stacks on player 2 (middle carries top)")
	_check(mgr.get_carrier_of(3) == 2, "carrier of 3 is 2")
	_check(mgr.get_carrier_of(1) == -1, "base player 1 has no carrier")
	var stack: Array[int] = mgr.get_stack_from_base(1)
	_check(stack.size() == 3 and stack[0] == 1 and stack[1] == 2 and stack[2] == 3, "stack from base is [1, 2, 3]")
	# Cycle: stacking player 1 onto player 3 loops back onto the rider's own chain.
	_check(not mgr.try_stack_player(1, 3), "cycle (1 onto 3) rejected")
	# Height: a 4th rider would make the stack height 4 > MAX_STACK_HEIGHT.
	_check(not mgr.try_stack_player(4, 3), "4th rider rejected (MAX_STACK_HEIGHT == 3)")
	_check(mgr.get_carrier_of(4) == -1, "rejected rider stays free")
	_check(stack_events.size() == 2, "totem_stack_changed emitted per successful stack")

	# --- sync_stack_positions aligns Y offsets ----------------------------
	var p1: CharacterBody2D = players[1]
	var p2: CharacterBody2D = players[2]
	var p3: CharacterBody2D = players[3]
	p1.global_position = Vector2(200.0, 300.0)
	mgr.sync_stack_positions(players)
	_check(p2.global_position == Vector2(200.0, 300.0 - 26.0), "player 2 synced to STACK_OFFSET_Y above carrier")
	_check(p3.global_position == Vector2(200.0, 300.0 - 52.0), "player 3 synced two levels above the base")

	# --- Mid-Air Partner Throw Boost ------------------------------------
	var launch: Vector2 = mgr.perform_partner_throw(2, 3, 1.0, players)
	_check(launch == Vector2(280.0, -390.0), "launch velocity matches THROW_BOOST_VELOCITY")
	_check(mgr.get_carrier_of(3) == -1, "rider 3 detached from carrier")
	var stack_after: Array[int] = mgr.get_stack_from_base(1)
	_check(stack_after.size() == 2 and stack_after[0] == 1 and stack_after[1] == 2, "stack collapses to [1, 2] after throw")
	_check(p3.velocity == Vector2(280.0, -390.0), "rider velocity set to launch velocity")
	_check(p3.get_meta("throw_boosted", false) == true, "brief boost tag granted")
	_check(throw_events.size() == 1 and int(throw_events[0][0]) == 2 and int(throw_events[0][1]) == 3, "partner_thrown emitted with (thrower, rider)")

	# --- Dual-Stomp Shockwave --------------------------------------------
	var near_enemy := MockEnemy.new()
	near_enemy.global_position = Vector2(250.0, 300.0)
	root.add_child(near_enemy)
	var meta_only_enemy := Node2D.new()
	meta_only_enemy.global_position = Vector2(180.0, 290.0)
	root.add_child(meta_only_enemy)
	var far_enemy := MockEnemy.new()
	far_enemy.global_position = Vector2(2000.0, 300.0)
	root.add_child(far_enemy)
	var enemies: Array = [near_enemy, meta_only_enemy, far_enemy]

	# Peer 1 pounds alone -> no shockwave yet.
	var res_alone := mgr.register_ground_pound(1, Vector2(200.0, 300.0), 1.0, enemies)
	_check(res_alone.get("triggered") == false, "solo ground pound does not trigger")

	# Peer 2 pounds 0.15s later within 100px -> shockwave at midpoint.
	var res_dual := mgr.register_ground_pound(2, Vector2(260.0, 300.0), 1.15, enemies)
	_check(res_dual.get("triggered") == true, "simultaneous nearby pounds trigger shockwave")
	var center: Vector2 = res_dual.get("center", Vector2.ZERO)
	_check(center == Vector2(230.0, 300.0), "shockwave centers at the peers' midpoint")
	_check(int(res_dual.get("hit_count", 0)) == 2, "both nearby enemies hit, far enemy spared")
	_check(near_enemy.stomps == 1, "enemy with take_stomp() was stomped")
	_check(meta_only_enemy.get_meta("shockwave_stunned", false) == true, "method-less enemy tagged shockwave_stunned")
	_check(far_enemy.stomps == 0, "far enemy untouched (outside SHOCKWAVE_RADIUS)")
	_check(shock_events.size() == 1, "dual_stomp_shockwave emitted once")

	# Late stomp at t=2.0 is outside the window -> no trigger.
	var res_late := mgr.register_ground_pound(3, Vector2(205.0, 300.0), 2.0, enemies)
	_check(res_late.get("triggered") == false, "late stomp at t=2.0 does not trigger")

	# Cleanup.
	for peer_id in range(1, 5):
		root.remove_child(players[peer_id])
		players[peer_id].free()
	root.remove_child(near_enemy)
	near_enemy.free()
	root.remove_child(meta_only_enemy)
	meta_only_enemy.free()
	root.remove_child(far_enemy)
	far_enemy.free()
	root.remove_child(mgr)
	mgr.free()

	return false


func _check(cond: bool, label: String) -> void:
	if not cond:
		_ok = false
		push_error("M77 check failed: " + label)