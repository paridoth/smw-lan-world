extends SceneTree

## M07 headless test: smooth multiplayer player sync & configurable party rules.
## Verifies 30Hz snapshot handling (snap vs. lerp), solid-collision party rule,
## head bounce, grab/carry, and throw-release behavior between two players.

const STEP: float = 1.0 / 60.0
const PLAYER_SCRIPT_PATH := "res://scripts/player/player.gd"

var _frame_count: int = 0
var _ok: bool = true
var _ran: bool = false
var _p1: Node2D = null  # local player, peer_id=1
var _p2: Node2D = null  # remote player, peer_id=2

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle one frame before building/verifying.
func _process(_delta: float) -> bool:
	if _ran:
		return true
	if _frame_count < 2:
		_frame_count += 1
		return false
	_ran = true
	_run_tests()
	return true

func _fail(message: String) -> void:
	print("FAIL: M07 — ", message)
	_ok = false

func _spawn_player(peer_id: int, local: bool) -> Node2D:
	var p: Node2D = (load(PLAYER_SCRIPT_PATH) as GDScript).new()
	p.name = "P%d" % peer_id
	root.add_child(p)
	p.configure(peer_id, "P%d" % peer_id, Color("#e73b2f"), local, "hub_meadow")
	return p

func _run_tests() -> void:
	_p1 = _spawn_player(1, true)
	_p2 = _spawn_player(2, false)

	var origin := Vector2(500.0, 480.0)

	# --- 1) Remote sync: small delta (16px) lerps smoothly, never teleports ---
	_p1.global_position = origin
	_p2.global_position = origin
	_p2._rpc_sync_state(origin, Vector2.ZERO, 1, "idle", false, "hub_meadow", 0.0)
	if not _p2._has_remote_target:
		_fail("first snapshot should arm the remote target")
	var small_target := origin + Vector2(16.0, 0.0)
	_p2._rpc_sync_state(small_target, Vector2.RIGHT * 40.0, 1, "walk", false, "hub_meadow", 0.0)
	if _p2.global_position != origin:
		_fail("sub-256px snapshot should NOT snap; position moved to " + str(_p2.global_position))
	_p2._physics_process(STEP)
	var after_one := _p2.global_position.x
	if after_one <= origin.x or after_one >= small_target.x:
		_fail("remote player should lerp toward the target, x=" + str(after_one))
	for i in range(120):
		_p2._physics_process(STEP)
	if absf(_p2.global_position.x - small_target.x) > 0.5:
		_fail("remote player should converge onto the target, x=" + str(_p2.global_position.x))

	# --- 2) Remote sync: large delta (32768px area warp) snaps immediately ---
	var warp_target := origin + Vector2(32768.0, 0.0)
	_p2._rpc_sync_state(warp_target, Vector2.ZERO, 1, "idle", false, "sunlit_plains", 0.0)
	if _p2.global_position != warp_target:
		_fail("warp-sized snapshot should snap instantly, got " + str(_p2.global_position))
	if _p2.current_area_id != "sunlit_plains":
		_fail("snapshot should carry the remote player's area id")
	# Restore P2 to the hub so the same-area party-rule tests below can proceed.
	_p2._has_remote_target = false
	_p2.current_area_id = "hub_meadow"
	_p2.global_position = origin

	# --- 3) Party rule: player_solid_collision toggles collision bit 4 ---
	_p1.apply_party_rules({"player_solid_collision": true})
	if (_p1.collision_mask & 4) == 0:
		_fail("solid-collision rule should set bit 4 (players solid), mask=" + str(_p1.collision_mask))
	_p1.apply_party_rules({"player_solid_collision": false})
	if _p1.collision_mask & 4 != 0:
		_fail("clearing the solid-collision rule should clear bit 4, mask=" + str(_p1.collision_mask))

	# --- 4) Party rule: head bounce on a same-area falling player ---
	var bounce_hits: Array = []
	_p1.head_bounced.connect(func(pid: int): bounce_hits.append(pid))
	_p2.global_position = origin
	_p2.velocity = Vector2.ZERO
	_p1.global_position = origin + Vector2(0.0, -18.0)  # just above P2's head band (feet origin)
	_p1.velocity = Vector2(0.0, 120.0)                  # falling onto the head
	var bounced_id: int = _p1.check_head_bounce([_p2], {"player_head_bounce": true})
	if bounced_id != 2:
		_fail("head bounce should return peer id 2, got " + str(bounced_id))
	if bounce_hits.size() != 1 or bounce_hits[0] != 2:
		_fail("head_bounced signal should fire with target peer 2")
	if _p1.velocity.y > -280.0:
		_fail("head bounce should launch P1 upward at <= -280 px/s, got y=" + str(_p1.velocity.y))
	bounce_hits.clear()
	var no_bounce_rules := {"player_head_bounce": false}
	if _p1.check_head_bounce([_p2], no_bounce_rules) != 0:
		_fail("head bounce disabled by rules should return 0")

	# --- 5) Party rule: grab + carry + throw release ---
	var grabbed_hits: Array = []
	_p1.grabbed_player.connect(func(pid: int): grabbed_hits.append(pid))
	_p1.global_position = origin
	_p1.velocity = Vector2.ZERO
	_p2._has_remote_target = false
	_p2.global_position = origin + Vector2(10.0, 0.0)
	if not _p1.try_grab_player(_p2, {"player_grab_throw": true}):
		_fail("try_grab_player should succeed on a nearby same-area free player")
	if grabbed_hits.size() != 1 or grabbed_hits[0] != 2:
		_fail("grabbed_player signal should fire with target peer 2")
	if _p1.carried_peer_id != 2 or _p2.carried_by_peer_id != 1:
		_fail("carry bookkeeping should link P1 <-> P2")
	if _p2.global_position != origin + Vector2(0.0, -24.0):
		_fail("grabbed player should sit at grabber + (0,-24), got " + str(_p2.global_position))
	var throws: Array = []  # each entry: [peer_id: int, velocity: Vector2]
	_p1.threw_player.connect(func(pid, vel): throws.append([pid, vel]))
	_p1.release_carried_player(_p2)
	if _p1.carried_peer_id != 0 or _p2.carried_by_peer_id != 0:
		_fail("release should clear carry state on both players")
	if throws.size() != 1 or throws[0][0] != 2:
		_fail("threw_player signal should fire with target peer 2")
	var launch_vel: Vector2 = throws[0][1] if throws.size() == 1 else Vector2.ZERO
	if launch_vel == Vector2.ZERO or launch_vel.y >= 0.0:
		_fail("thrown player should get a non-zero upward launch velocity, got " + str(launch_vel))
	if _p2.velocity == Vector2.ZERO:
		_fail("released player's own velocity should be set to the throw velocity")

	# --- Cleanup ---
	for p in [_p1, _p2]:
		if is_instance_valid(p):
			root.remove_child(p)
			p.free()

	if _ok:
		print("PASS: M07")
	else:
		print("FAIL: M07 assertions failed")
	quit(0 if _ok else 1)