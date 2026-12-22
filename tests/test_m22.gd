extends SceneTree

## M22 headless test: Cape Feather spin attack, slow-float flutter, P-Meter
## takeoff flight, rhythmic dive + pull-up arcs, and dive-bomb quake landing.

const STEP: float = 1.0 / 60.0
const PLAYER_SCRIPT_PATH := "res://scripts/player/player.gd"

var _frame_count: int = 0
var _ok: bool = true
var _ran: bool = false
var _test_ground: StaticBody2D = null
var _player: CharacterBody2D = null  # Player.new() via load(); dynamic dispatch
var _enemy: CharacterBody2D = null
var _quake_seen: bool = false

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
	print("FAIL: M22 — ", message)
	_ok = false

func _neutral_input() -> Dictionary:
	return {"move_x": 0.0, "run": false, "jump_pressed": false, "jump_held": false,
			"spin_pressed": false, "down": false, "interact_pressed": false}

func _input_with(overrides: Dictionary) -> Dictionary:
	var input := _neutral_input()
	for key in overrides:
		input[key] = overrides[key]
	return input

func _step(frames: int, overrides: Dictionary = {}) -> void:
	for i in range(frames):
		_player.simulate_step(STEP, _input_with(overrides))

func _run_tests() -> void:
	# --- Dedicated long flat runway far from the spatial grid (top surface y=480) ---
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

	_player = (load(PLAYER_SCRIPT_PATH) as GDScript).new() as CharacterBody2D
	_player.name = "TestCapePlayer"
	root.add_child(_player)
	_player.configure(1, "CapeTester", Color("#e73b2f"), false)
	_player.global_position = Vector2(49000.0, 480.0)
	_step(10)  # settle onto the runway floor

	# --- 1) Cape spin defeats a nearby enemy, then respects its cooldown ---
	var enemy_script := load("res://scripts/world/test_enemy.gd") as GDScript
	_enemy = enemy_script.new() as CharacterBody2D
	root.add_child(_enemy)
	_enemy.global_position = _player.global_position + Vector2(16.0, 0.0)
	_player.set_power_state("cape")
	if int(_player.try_cape_spin([_enemy])) != 1:
		_fail("cape spin should hit exactly the nearby enemy (returned " \
				+ str(_player.try_cape_spin([_enemy])) + ")")
	if not bool(_enemy.get("is_defeated")) or _enemy.visible:
		_fail("spun-over enemy should be defeated and hidden")
	if int(_player.try_cape_spin([_enemy])) != 0:
		_fail("cape spin within cooldown should return 0")
	_player.set_power_state("super")  # downgrade cancels cape state entirely
	if int(_player.try_cape_spin([_enemy])) != 0:
		_fail("non-cape player's spin attempt should return 0")

	# --- 2) Slow-fall float: jump_held while falling caps the fall speed ---
	_player.set_power_state("cape")
	_player.global_position = Vector2(49000.0, 300.0)  # airborne above the runway
	_player.velocity = Vector2(0.0, 270.0)             # fast fall before flutter
	_step(2, {"jump_held": true})  # frame 1 refreshes stale floor state, frame 2 flutters
	if _player.velocity.y > 85.0 + 0.001:
		_fail("cape float should cap velocity.y at 85.0, got " + str(_player.velocity.y))

	# --- 3) P-Meter takeoff: full meter + jump enters ascend & rises strongly ---
	_player.global_position = Vector2(49000.0, 479.0)
	_player.velocity = Vector2.ZERO
	_step(5)  # land back on the floor
	if not _player.is_on_floor():
		_fail("cape player should be grounded before the takeoff test")
	_player.p_meter = 2.0  # above 1.0: the per-frame decay runs before the jump check
	_step(1, {"jump_pressed": true})
	if not bool(_player.get("is_cape_flying")) or str(_player.get("cape_phase")) != "ascend":
		_fail("full P-Meter cape jump should start flight in 'ascend' phase")
	var takeoff_y: float = _player.global_position.y
	_step(30, {"jump_held": true})  # ~0.5s of held ascent
	var rise: float = takeoff_y - _player.global_position.y
	if rise < 60.0:
		_fail("cape ascend should rise strongly (>60px), got " + str(rise))

	# --- 4) Rhythmic dive + pull-up: forward pitches into 'dive', back pulls up ---
	_step(20, {"jump_held": true})  # finish the 0.70s ascend window
	if str(_player.get("cape_phase")) == "ascend":
		_fail("ascend timer should have expired into glide")
	_step(24, {"move_x": 1.0})     # hold forward: dive-bomb, banking energy
	var energy: float = float(_player.get("cape_dive_energy"))
	if str(_player.get("cape_phase")) != "dive" or energy < 0.4:
		_fail("forward input should pitch into 'dive' with energy >= 0.4 (got " \
				+ str(energy) + ")")
	_step(1, {"move_x": -1.0})     # tap back: pull-up spends the dive energy
	if float(_player.velocity.y) > -100.0 or str(_player.get("cape_phase")) != "glide":
		_fail("pull-up should launch upward into glide (vy=" \
				+ str(_player.velocity.y) + ", phase=" \
				+ str(_player.get("cape_phase")) + ")")

	# --- 5) Dive-bomb landing emits the quake and clears flight state ---
	_player.cape_dive_quake.connect(func(_pid: int, _pos: Vector2) -> void: _quake_seen = true)
	_step(90, {"move_x": 1.0})     # dive back down onto the runway
	if not _quake_seen:
		_fail("dive-bomb landing (>= 200 px/s) should emit cape_dive_quake")
	if bool(_player.get("is_cape_flying")) or str(_player.get("cape_phase")) != "none":
		_fail("landing should clear is_cape_flying and reset cape_phase")

	# --- Cleanup ---
	if is_instance_valid(_enemy):
		root.remove_child(_enemy)
		_enemy.free()
	if is_instance_valid(_player):
		root.remove_child(_player)
		_player.free()
	if is_instance_valid(_test_ground):
		root.remove_child(_test_ground)
		_test_ground.free()

	if _ok:
		print("PASS: M22")
	else:
		print("FAIL: M22 assertions failed")
	quit(0 if _ok else 1)