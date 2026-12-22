extends SceneTree

## M15 headless test: unified carry, drop, kick & upward-throw system.
## Verifies pickup state + carry-follow offset, drop / throw_up / kick release
## modes and velocities, Koopa-shell wall ricochet, and the underwater
## carry-speed bonus triggered by carrying an item.

const STEP: float = 1.0 / 60.0

var _frame_count: int = 0
var _ok: bool = true
var _ran: bool = false # terminal guard (AGENTS.md headless-hang rule)
var _player = null     # Player.new() via load(), dispatched dynamically
var _shell: CharacterBody2D = null
var _wall: StaticBody2D = null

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

	var c_script := load("res://scripts/world/carryable.gd") as GDScript
	_shell = c_script.new()
	_shell.name = "TestShell"
	_shell.item_type = "shell"
	root.add_child(_shell)
	_shell.set_physics_process(false) # step manually for determinism
	_shell.global_position = _player.global_position

	# Ground the shell slides along (World layer, top surface at y = 400).
	var floor_body := StaticBody2D.new()
	floor_body.position = Vector2(1050.0, 408.0)
	floor_body.collision_layer = 1
	var fshape := CollisionShape2D.new()
	var frect := RectangleShape2D.new()
	frect.size = Vector2(400.0, 16.0)
	fshape.shape = frect
	floor_body.add_child(fshape)
	root.add_child(floor_body)

	# Wall the shell can ricochet off (World layer).
	_wall = StaticBody2D.new()
	_wall.position = Vector2(1060.0, 350.0)
	_wall.collision_layer = 1
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(16.0, 100.0)
	shape.shape = rect
	_wall.add_child(shape)
	root.add_child(_wall)

func _fail(message: String) -> void:
	print("FAIL: M15 — ", message)
	_ok = false

# ------------------------------------------------------------------ tests

func _run_tests() -> void:
	_test_pickup_and_follow()
	_test_drop_mode()
	_test_throw_up_mode()
	_test_kick_mode_and_wall_ricochet()
	_test_underwater_carry_bonus()
	if _ok:
		print("PASS: M15")
	else:
		print("FAIL: M15 assertions failed")
	quit(0 if _ok else 1)

func _test_pickup_and_follow() -> void:
	_player.velocity = Vector2.ZERO
	_player.facing = 1
	if not bool(_player.try_pickup_item(_shell)):
		_fail("try_pickup_item should succeed on an idle shell")
		return
	if String(_shell.get("state")) != "carried":
		_fail("shell state should be 'carried' after pickup, got '%s'" % _shell.get("state"))
	if not (_player.get("carried_item") == _shell):
		_fail("player.carried_item should reference the shell")
	# Carried items follow the carrier at facing * 12, -10 offset.
	_shell.step_carryable(STEP)
	var expected: Vector2 = (_player as Node2D).global_position + Vector2(12.0, -10.0)
	if _shell.global_position.distance_to(expected) > 0.5:
		_fail("carried shell should sit at carrier + (12, -10), got %s" % _shell.global_position)

func _test_drop_mode() -> void:
	var mode := String(_player.release_carried_item(true, false))
	if mode != "drop":
		_fail("hold_down release should return 'drop', got '%s'" % mode)
	if String(_shell.get("state")) != "idle":
		_fail("'drop' should settle the shell to state 'idle', got '%s'" % _shell.get("state"))
	var vx := absf(_shell.velocity.x)
	if vx > 24.1 or vx < 0.0:
		_fail("drop horizontal speed %f should be a gentle DROP_SPEED_X (24.0)" % _shell.velocity.x)
	if _player.get("carried_item") != null:
		_fail("carried_item should be cleared after release")

func _test_throw_up_mode() -> void:
	_shell.global_position = _player.global_position
	if not bool(_player.try_pickup_item(_shell)):
		_fail("re-pickup after drop should succeed")
		return
	var mode := String(_player.release_carried_item(false, true))
	if mode != "throw_up":
		_fail("hold_up release should return 'throw_up', got '%s'" % mode)
	if _shell.velocity.y > -300.0:
		_fail("throw_up velocity.y %f should be <= -300.0" % _shell.velocity.y)

func _test_kick_mode_and_wall_ricochet() -> void:
	_shell.global_position = _player.global_position
	if not bool(_player.try_pickup_item(_shell)):
		_fail("re-pickup after throw should succeed")
		return
	var mode := String(_player.release_carried_item(false, false))
	if mode != "kick":
		_fail("neutral release should return 'kick', got '%s'" % mode)
	if String(_shell.get("state")) != "sliding":
		_fail("shell kick should enter state 'sliding', got '%s'" % _shell.get("state"))
	if absf(_shell.velocity.x) < 200.0:
		_fail("kick speed %f should be >= 200 px/s" % _shell.velocity.x)
	# Slide right into the wall: facing must ricochet.
	var hit_wall: bool = false
	for i in range(60):
		_shell.step_carryable(STEP)
		if _shell.is_on_wall():
			hit_wall = true
			break
	if not hit_wall:
		_fail("sliding shell never reached the wall")
	elif int(_shell.get("facing")) != -1 or float(_shell.velocity.x) > -200.0:
		_fail("wall ricochet should reverse facing/velocity, got facing %s vel %s" \
				% [_shell.get("facing"), _shell.velocity])

func _test_underwater_carry_bonus() -> void:
	_player.set_in_water(true, 240.0)
	_shell.global_position = _player.global_position + Vector2(12.0, -10.0)
	if not bool(_player.try_pickup_item(_shell)):
		_fail("pickup underwater (carrying an item) should succeed")
		return
	for i in range(45): # 0.75s of rightward push, pinned in place
		_player.global_position = Vector2(1000.0, 340.0)
		_player.simulate_step(STEP, {"move_x": 1.0})
	if _player.velocity.x <= 80.0:
		_fail("carrying an item underwater should raise the swim cap (> 80 px/s), got %f" % _player.velocity.x)