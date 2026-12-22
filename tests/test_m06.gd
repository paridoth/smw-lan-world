extends SceneTree

## M06 headless test: faithful SMW core player physics & area-clamped camera.
## Verifies ground landing, standing-jump height envelope, run/P-Meter speed
## scaling, spin jump state, and camera limit clamping + warp teleport.

const STEP: float = 1.0 / 60.0
const PLAYER_SCRIPT_PATH := "res://scripts/player/player.gd"

var _frame_count: int = 0
var _ok: bool = true
var _ran: bool = false
var _registry: Node = null
var _area_node: Node2D = null
var _player: Node2D = null  # untyped-ish: Player.new() via load(), methods dispatched dynamically
var _test_ground: StaticBody2D = null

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
	_run_tests()
	return true

func _fail(message: String) -> void:
	print("FAIL: M06 — ", message)
	_ok = false

func _neutral_input() -> Dictionary:
	return {"move_x": 0.0, "run": false, "jump_pressed": false, "jump_held": false,
			"spin_pressed": false, "down": false, "interact_pressed": false}

func _step(frames: int) -> void:
	for i in range(frames):
		_player.simulate_step(STEP, _neutral_input())

func _run_tests() -> void:
	_registry = root.get_node_or_null("AreaRegistry")
	if _registry == null:
		_registry = load("res://autoload/area_registry.gd").new()
		_registry.name = "AreaRegistry"
		root.add_child(_registry)

	# --- Build hub_meadow and spawn the local player at its default warp-in point ---
	_area_node = AreaBuilder.build_area("hub_meadow", _registry)
	root.add_child(_area_node)

	_player = (load(PLAYER_SCRIPT_PATH) as GDScript).new()
	_player.name = "TestPlayer"
	root.add_child(_player)
	_player.configure(1, "Tester", Color("#e73b2f"), true)
	_player.global_position = _registry.get_world_spawn("hub_meadow", "default")
	_player.apply_area_camera_limits(_registry.get_world_bounds("hub_meadow"))

	# --- 1) Clean landing on the plaza floor (top surface at y=480) ---
	_step(90)
	if not _player.is_on_floor():
		_fail("player should be standing on the floor after settling")
	if absf(_player.global_position.y - 480.0) > 2.0:
		_fail("player feet should rest at y=480, got " + str(_player.global_position.y))

	# --- 2) Standing jump peak displacement within the SMW envelope (42..72 px) ---
	var start_y: float = _player.global_position.y
	var peak_y: float = start_y
	for i in range(90):
		var input := _neutral_input()
		input["jump_pressed"] = i == 0
		input["jump_held"] = i > 0 and i < 40
		_player.simulate_step(STEP, input)
		peak_y = minf(peak_y, _player.global_position.y)
	var rise: float = start_y - peak_y
	if rise < 42.0 or rise > 72.0:
		_fail("standing jump rise should be 42..72 px, got " + str(rise))
	_step(90)  # settle back onto the floor
	if not _player.is_on_floor():
		_fail("player should land again after the jump arc")

	# --- 3) Spin jump: airborne spin state that clears on landing ---
	_player.simulate_step(STEP, {"move_x": 0.0, "run": false, "jump_pressed": false,
			"jump_held": false, "spin_pressed": true, "down": false, "interact_pressed": false})
	if _player.is_on_floor():
		_fail("spin jump should leave the ground")
	if not _player.is_spinning:
		_fail("spin jump should set is_spinning while airborne")
	var landed_after_spin := false
	for i in range(120):
		_player.simulate_step(STEP, _neutral_input())
		if _player.is_on_floor():
			landed_after_spin = true
			if _player.is_spinning:
				_fail("is_spinning should reset to false on landing")
			break
	if not landed_after_spin:
		_fail("spin-jumping player never landed within 120 frames")

	# --- 4) Run + move_right accelerates toward P-Speed max and fills the P-Meter ---
	# Dedicated long flat runway far from the spatial grid so nothing blocks the run.
	_test_ground = StaticBody2D.new()
	_test_ground.name = "TestRunway"
	_test_ground.collision_layer = 1
	_test_ground.collision_mask = 0
	root.add_child(_test_ground)
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(6000.0, 64.0)
	shape.shape = rect
	shape.position = Vector2(50000.0, 512.0)  # top surface at y=480
	_test_ground.add_child(shape)

	_player.velocity = Vector2.ZERO
	_player.p_meter = 0.0
	_player.global_position = Vector2(49000.0, 479.0)
	for i in range(300):  # 5 seconds of held run + right
		var input := _neutral_input()
		input["move_x"] = 1.0
		input["run"] = true
		_player.simulate_step(STEP, input)
	if absf(_player.velocity.x) < 170.0:
		_fail("run + P-Meter should push velocity toward ~%d px/s, got %f" % [180, absf(_player.velocity.x)])
	if _player.p_meter < 0.99:
		_fail("p_meter should reach 1.0 while running fast, got " + str(_player.p_meter))

	# --- 5) Camera limits match hub_meadow bounds; warp teleport re-clamps ---
	var camera := _player.get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		_fail("player has no Camera2D child")
	else:
		if not camera.enabled:
			_fail("local player's Camera2D should be enabled")
		if camera.limit_left != 0 or camera.limit_top != 0 \
				or camera.limit_right != 1440 or camera.limit_bottom != 544:
			_fail("camera limits should be hub_meadow world bounds (0,0,1440,544), got (%d,%d,%d,%d)" % [
				camera.limit_left, camera.limit_top, camera.limit_right, camera.limit_bottom])

	_player.teleport_to_area(
		"sunlit_plains",
		_registry.get_world_spawn("sunlit_plains", "default"),
		_registry.get_world_bounds("sunlit_plains")
	)
	if _player.current_area_id != "sunlit_plains":
		_fail("current_area_id should be sunlit_plains after teleport, in " + _player.current_area_id)
	if camera != null and camera.limit_left != 32768:
		_fail("camera.limit_left should be 32768 for slot 1, got " + str(camera.limit_left))
	if _player.velocity != Vector2.ZERO:
		_fail("teleport_to_area should zero the player's velocity")

	# --- Cleanup ---
	if is_instance_valid(_test_ground):
		root.remove_child(_test_ground)
		_test_ground.free()
	if is_instance_valid(_player):
		root.remove_child(_player)
		_player.free()
	if is_instance_valid(_area_node):
		root.remove_child(_area_node)
		_area_node.free()
	if is_instance_valid(_registry):
		root.remove_child(_registry)
		_registry.free()

	if _ok:
		print("PASS: M06")
	else:
		print("FAIL: M06 assertions failed")
	quit(0 if _ok else 1)