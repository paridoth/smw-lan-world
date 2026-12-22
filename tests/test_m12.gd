extends SceneTree

## M12 headless test: moving platforms, donut lifts & note bounce blocks.
## Verifies linear/circular platform paths, the full donut shake->fall->
## respawn cycle, and normal/high note-block bounce velocities.

const STEP: float = 1.0 / 60.0

var _frame_count: int = 0
var _ok: bool = true
var _ran: bool = false # terminal guard (AGENTS.md headless-hang rule)
# Signal observers as members: Godot 4 lambdas capture locals by value.
var _saw_shaking: bool = false
var _saw_falling: bool = false
var _saw_respawn: bool = false
var _emitted_player: Node = null
var _emitted_vel: float = 0.0

# ------------------------------------------------------------------ lifecycle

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
	print("FAIL: M12 — ", message)
	_ok = false

# ------------------------------------------------------------------ tests

func _run_tests() -> void:
	_test_platform_linear()
	_test_platform_circular()
	_test_donut_cycle()
	_test_note_block_bounce()
	if _ok:
		print("PASS: M12")
	else:
		print("FAIL: M12 assertions failed")
	quit(0 if _ok else 1)

# --- Moving platforms ------------------------------------------------------

func _test_platform_linear() -> void:
	var platform = (load("res://scripts/world/moving_platform.gd") as GDScript).new()
	platform.position = Vector2(100.0, 200.0)
	platform.mode = "linear"
	platform.travel_offset = Vector2(96.0, 0.0)
	platform.period = 3.0
	platform._ready() # capture origin == position; no tree needed (no physics ticks)

	if platform.origin != Vector2(100.0, 200.0):
		_fail("linear: origin should capture initial position")
	if platform.collision_layer != 2 or platform.collision_mask != 0:
		_fail("linear: platform should be layer 2 (OneWay), mask 0")

	# Half a period into the cosine ease -> fully traversed offset.
	platform.step_platform(1.5)
	if platform.position.distance_to(platform.origin + Vector2(96.0, 0.0)) > 0.01:
		_fail("linear: after half a period the platform should sit at origin + travel_offset")

	platform.free()

func _test_platform_circular() -> void:
	var platform = (load("res://scripts/world/moving_platform.gd") as GDScript).new()
	platform.position = Vector2(300.0, 150.0)
	platform.mode = "circular"
	platform.radius = 48.0
	platform.angular_speed = 1.5
	platform._ready()

	for i in range(30):
		platform.step_platform(STEP)
		var orbit: Vector2 = platform.position - platform.origin
		if absf(orbit.length() - 48.0) > 0.01:
			_fail("circular: platform should orbit at exactly the radius, got " + str(orbit.length()))
			break

	platform.free()

# --- Donut lift --------------------------------------------------------------

func _test_donut_cycle() -> void:
	var donut = (load("res://scripts/world/donut_lift.gd") as GDScript).new()
	donut.position = Vector2(500.0, 300.0)
	donut._ready()

	if donut.origin != Vector2(500.0, 300.0):
		_fail("donut: origin should capture initial position")

	donut.connect("started_shaking", func() -> void: _saw_shaking = true)
	donut.connect("started_falling", func() -> void: _saw_falling = true)
	donut.connect("respawned", func() -> void: _saw_respawn = true)

	# idle + standing -> shaking.
	donut.step_donut(STEP, true)
	if donut.state != "shaking" or not _saw_shaking:
		_fail("donut: standing on an idle lift should trigger 'shaking'")

	# Stay standing through the shake window into falling; y must increase.
	var fall_started_y: float = 0.0
	var fell: bool = false
	for i in range(int(3.0 / STEP)):
		donut.step_donut(STEP, true)
		if donut.state == "falling":
			if not fell:
				fell = true
				fall_started_y = donut.position.y
			elif donut.position.y <= fall_started_y + 1.0:
				_fail("donut: y should increase while falling")
				break
		elif donut.state == "respawning":
			break

	if not fell or not _saw_falling:
		_fail("donut: shake window (~0.55s) should transition to falling with rising y")

	# Stop standing, ride out the fall + respawn delay -> back to idle at origin.
	for i in range(int(4.0 / STEP)):
		donut.step_donut(STEP, false)
	if donut.state != "idle" or not _saw_respawn:
		_fail("donut: full cycle should return to idle and emit respawned")
	elif donut.position != donut.origin:
		_fail("donut: lift should respawn exactly at origin")

	donut.free()

# --- Note block ---------------------------------------------------------------

func _test_note_block_bounce() -> void:
	var block = (load("res://scripts/world/note_block.gd") as GDScript).new()
	block._ready()

	if block.collision_layer != 1 or block.collision_mask != 0:
		_fail("note block: should be layer 1 (World), mask 0")

	var player := CharacterBody2D.new()
	player.velocity = Vector2(60.0, 40.0)

	block.connect("player_bounced", func(body: Node, vel_y: float) -> void:
		_emitted_player = body
		_emitted_vel = vel_y)

	var vel_normal: float = block.bounce_player(player, false)
	if absf(vel_normal - (-240.0)) > 0.001 or absf(player.velocity.y - (-240.0)) > 0.001:
		_fail("note block: normal bounce should set velocity.y == -240.0")
	if absf(player.velocity.x - 60.0) > 0.001:
		_fail("note block: normal bounce should preserve horizontal velocity")

	var vel_high: float = block.bounce_player(player, true)
	if absf(vel_high - (-360.0)) > 0.001 or absf(player.velocity.y - (-360.0)) > 0.001:
		_fail("note block: held-jump bounce should set velocity.y == -360.0")
	if _emitted_player != player or absf(_emitted_vel - (-360.0)) > 0.001:
		_fail("note block: player_bounced signal should fire with the bounce velocity")

	player.free()
	block.free()