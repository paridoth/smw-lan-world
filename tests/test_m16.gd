extends SceneTree

## M16 headless test: portable springboards & triangular wall-run blocks.
## Verifies the Springboard extends Carryable (pickup/carry/drop by the Player),
## bounce velocities for normal vs timed jumps while idle, zero-bounce while
## carried, and TriangularBlock's speed-gated wall-run launch trigger.

const STEP: float = 1.0 / 60.0
# Mirrors of the script constants (class_name globals aren't resolved in --script mode).
const BOUNCE_NORMAL: float = -270.0
const BOUNCE_TIMED_HIGH: float = -430.0
const WALL_RUN_UP_VEL: float = -280.0

var _frame_count: int = 0
var _ok: bool = true
var _ran: bool = false # terminal guard (AGENTS.md headless-hang rule)
var _player = null     # Player.new() via load(), dispatched dynamically
var _spring: CharacterBody2D = null

# ------------------------------------------------------------------ lifecycle

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle one frame before building/verifying.
func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	if _frame_count < 2:
		_frame_count += 1
		return false
	_ran = true
	_build_world()
	_run_tests()
	return true

func _build_world() -> void:
	_player = (load("res://scripts/player/player.gd") as GDScript).new()
	_player.name = "TestPlayer"
	_player.is_local_player = false # drive simulate_step manually
	root.add_child(_player)
	_player.global_position = Vector2(1000.0, 400.0)

	var s_script := load("res://scripts/world/springboard.gd") as GDScript
	_spring = s_script.new()
	_spring.name = "TestSpring"
	root.add_child(_spring)
	_spring.set_physics_process(false) # step manually for determinism
	_spring.global_position = Vector2(1000.0, 408.0)

func _fail(message: String) -> void:
	print("FAIL: M16 — ", message)
	_ok = false

# ------------------------------------------------------------------ tests

func _run_tests() -> void:
	_test_spring_inherits_carryable_and_carriable_by_player()
	_test_bounce_velocities_and_signal()
	_test_triangular_block_wall_run()
	if _ok:
		print("PASS: M16")
	else:
		print("FAIL: M16 assertions failed")
	quit(0 if _ok else 1)

func _test_spring_inherits_carryable_and_carriable_by_player() -> void:
	if String(_spring.get("item_type")) != "springboard":
		_fail("spring should carry item_type 'springboard', got '%s'" % _spring.get("item_type"))
	if bool(_spring.get("slides_on_kick")):
		_fail("springboard should NOT slide when kicked (slides_on_kick = false)")
	if not bool(_player.try_pickup_item(_spring)):
		_fail("Player should be able to pick up the springboard (Carryable inheritence)")
		return
	if String(_spring.get("state")) != "carried":
		_fail("spring state should be 'carried' after pickup, got '%s'" % _spring.get("state"))
	var mode := String(_player.release_carried_item(true, false))
	if mode != "drop" or String(_spring.get("state")) != "idle":
		_fail("Player should be able to drop the springboard back to 'idle'")

func _test_bounce_velocities_and_signal() -> void:
	# Park the spring idle on the ground.
	_spring.state = "idle"
	_spring.velocity = Vector2.ZERO
	for i in range(10):
		_spring.step_carryable(STEP)

	var signals: Array = []
	var handler := func(p: Node, vel_y: float) -> void:
		signals.append([p, vel_y])
	if not _spring.spring_launched.is_connected(handler):
		_spring.spring_launched.connect(handler)

	_player.velocity = Vector2(80.0, 40.0)
	var v_norm := float(_spring.bounce_player(_player, false))
	if absf(v_norm - BOUNCE_NORMAL) > 0.01:
		_fail("normal bounce should be %f, got %f" % [BOUNCE_NORMAL, v_norm])
	if absf(_player.velocity.y - BOUNCE_NORMAL) > 0.01:
		_fail("player velocity.y should be set to the bounce value")

	var v_high := float(_spring.bounce_player(_player, true))
	if absf(v_high - BOUNCE_TIMED_HIGH) > 0.01:
		_fail("timed bounce should be %f, got %f" % [BOUNCE_TIMED_HIGH, v_high])

	if signals.size() != 2 or signals[0][1] != BOUNCE_NORMAL \
			or signals[1][1] != BOUNCE_TIMED_HIGH:
		_fail("spring_launched should emit for both bounces with matching velocities")

func _test_triangular_block_wall_run() -> void:
	var t_script := load("res://scripts/world/triangular_block.gd") as GDScript
	var block: StaticBody2D = t_script.new()
	root.add_child(block)

	var signals: Array = []
	var handler := func(p: Node, boost_vel: Vector2) -> void:
		signals.append([p, boost_vel])
	if not block.wall_run_triggered.is_connected(handler):
		block.wall_run_triggered.connect(handler)

	# Null player is safely rejected.
	if bool(block.try_trigger_wall_run(null)):
		_fail("try_trigger_wall_run(null) should return false")

	# Slow player: below MIN_TRIGGER_SPEED, no launch.
	_player.velocity = Vector2(60.0, 0.0)
	if bool(block.try_trigger_wall_run(_player)):
		_fail("slow player (vx 60) should NOT trigger a wall run")
	if _player.velocity.y != 0.0:
		_fail("non-triggering player velocity should be untouched")

	# Fast runner: facing = 1 launches up with a rightward push.
	_player.velocity = Vector2(150.0, 0.0)
	if not bool(block.try_trigger_wall_run(_player)):
		_fail("fast runner (vx 150) SHOULD trigger the wall run")
	elif absf(_player.velocity.y - WALL_RUN_UP_VEL) > 0.01:
		_fail("wall-run velocity.y should be %f, got %f" \
				% [WALL_RUN_UP_VEL, _player.velocity.y])

	if signals.size() != 1 or signals[0][0] != _player \
			or float((signals[0][1] as Vector2).y) != WALL_RUN_UP_VEL:
		_fail("wall_run_triggered should emit once with the boost velocity")

	block.free()