extends SceneTree

## M13 headless test: water volumes & SMW swimming physics.
## Verifies WaterVolume layering/surface math, signal-driven swim entry,
## capped sinking speed, jump/stroke kicks, carry-speed bonus underwater,
## surface-escape jumps, and clean exit of the swim state.

const STEP: float = 1.0 / 60.0

var _frame_count: int = 0
var _ok: bool = true
var _ran: bool = false # terminal guard (AGENTS.md headless-hang rule)
var _built: bool = false
var _volume: Node2D = null
var _player: CharacterBody2D = null

# ------------------------------------------------------------------ lifecycle

func _initialize() -> void:
	pass

# Frame-2 runner: build nodes, then wait for the Area2D overlap signal.
func _process(_delta: float) -> bool:
	if _ran:
		return true
	_frame_count += 1
	if not _built:
		_build_world()
		return false
	if _player != null and _player.is_in_water:
		_ran = true
		_run_tests()
		return true
	if _frame_count > 30:
		print("FAIL: M13 — player never registered water entry")
		quit(1)
	return false

func _build_world() -> void:
	_built = true
	var script := load("res://scripts/world/water_volume.gd") as GDScript
	_volume = script.new()
	_volume.volume_size = Vector2(200.0, 120.0)
	_volume.position = Vector2(200.0, 300.0)
	root.add_child(_volume) # _ready() wires collision + signals

	var p_script := load("res://scripts/player/player.gd") as GDScript
	_player = p_script.new()
	_player.is_local_player = false # no autonomous simulate_step from Input
	_player.position = Vector2(200.0, 350.0) # feet inside the water body (y 240..360)
	root.add_child(_player)

func _fail(message: String) -> void:
	print("FAIL: M13 — ", message)
	_ok = false

# ------------------------------------------------------------------ tests

func _run_tests() -> void:
	_test_volume_properties()
	_test_sink_speed_cap()
	_test_stroke_kick()
	_test_carry_speed_bonus()
	_test_surface_jump()
	_test_exit_water()
	if _ok:
		print("PASS: M13")
	else:
		print("FAIL: M13 assertions failed")
	quit(0 if _ok else 1)

func _test_volume_properties() -> void:
	if _volume.collision_layer != 128:
		_fail("WaterVolume collision_layer should be 128, got %d" % _volume.collision_layer)
	var surface_y: float = _volume.get_surface_y()
	if absf(surface_y - 240.0) > 0.001:
		_fail("get_surface_y() should be 240.0, got %f" % surface_y)

func _test_sink_speed_cap() -> void:
	if not bool(_player.is_in_water):
		_fail("expected is_in_water == true after entering the volume")
	_player.velocity = Vector2.ZERO
	for i in range(60): # 1.0s of sinking, pinned inside the volume
		_player.global_position = Vector2(200.0, 340.0)
		_player.simulate_step(STEP, {})
	if _player.velocity.y > 90.0:
		_fail("sink velocity %f exceeded SWIM_MAX_FALL (90.0)" % _player.velocity.y)
	if _player.anim_state != "swim":
		_fail("anim_state should be 'swim' underwater, got '%s'" % _player.anim_state)

func _test_stroke_kick() -> void:
	_player.global_position = Vector2(200.0, 340.0) # deep: stroke kick path
	_player.velocity.y = 0.0
	_player.simulate_step(STEP, {"jump_pressed": true})
	if _player.velocity.y > -130.0:
		_fail("stroke kick velocity %f should be <= -130.0" % _player.velocity.y)

func _test_carry_speed_bonus() -> void:
	# Free swimming: horizontal speed caps at SWIM_MAX_SPEED_X (65).
	_player.carried_peer_id = 0
	for i in range(45): # 0.75s of rightward push, pinned in place
		_player.global_position = Vector2(200.0, 340.0)
		_player.simulate_step(STEP, {"move_x": 1.0})
	if _player.velocity.x > 65.1:
		_fail("free swim speed %f exceeded cap 65.0" % _player.velocity.x)
	if absf(_player.velocity.x) < 55.0:
		_fail("free swim speed %f should approach 65.0" % _player.velocity.x)
	# Carrying a peer overhead raises the cap to SWIM_CARRY_SPEED_X (110).
	_player.carried_peer_id = 2
	for i in range(45):
		_player.global_position = Vector2(200.0, 340.0)
		_player.simulate_step(STEP, {"move_x": 1.0})
	if _player.velocity.x <= 80.0:
		_fail("carried swim speed %f should exceed 80.0" % _player.velocity.x)
	_player.carried_peer_id = 0

func _test_surface_jump() -> void:
	_player.global_position = Vector2(200.0, 250.0) # near surface (240 + 24 tolerance)
	_player.velocity.y = 0.0
	_player.simulate_step(STEP, {"up": true, "jump_pressed": true})
	if _player.velocity.y > -240.0:
		_fail("surface jump velocity %f should be <= -240.0" % _player.velocity.y)

func _test_exit_water() -> void:
	_player.set_in_water(false, 0.0)
	if _player.is_in_water:
		_fail("is_in_water should be false after exiting")