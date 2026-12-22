extends SceneTree

## M17 headless test: conveyor belts, ice physics & wind zones.
## Verifies: ice keeps a fast player much faster than plain ground after 0.3s,
## a standing zero-input player is carried right by a conveyor belt, and an
## airborne zero-input player accelerates in an active wind zone.

const STEP: float = 1.0 / 60.0

var _ran: bool = false # terminal guard (AGENTS.md headless-hang rule)
var _built: bool = false
var _frame_count: int = 0
var _ok: bool = true

var _ice_zone: Node2D = null
var _belt_zone: Node2D = null
var _wind_zone: Node2D = null
var _player_ice: CharacterBody2D = null
var _player_plain: CharacterBody2D = null
var _player_belt: CharacterBody2D = null
var _player_wind: CharacterBody2D = null

# ------------------------------------------------------------------ lifecycle

func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	if not _built:
		_built = true
		_build_world()
		_frame_count += 1
		return false
	_frame_count += 1
	if _frame_count < 2:
		return false # frame-2 runner: build now, assert next physics frame
	_ran = true
	_run_tests()
	return true

func _make_floor(center_x: float, width: float) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = Vector2(center_x, 300.0) # floor top surface at y = 300
	body.collision_layer = 1 # Layer 1 (bit 1): World
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(width, 64.0)
	shape.shape = rect
	shape.position = Vector2(0.0, 32.0)
	body.add_child(shape)
	root.add_child(body)
	return body

func _make_zone(zone_script: GDScript, type_name: String) -> Node2D:
	var zone: Area2D = zone_script.new()
	zone.modifier_type = type_name
	zone.position = Vector2(-1000.0, -1000.0) # parked off-screen; registered manually
	root.add_child(zone)
	return zone

func _make_player(x: float, y: float) -> CharacterBody2D:
	var script := load("res://scripts/player/player.gd") as GDScript
	var player: Player = script.new()
	player.is_local_player = false # no autonomous input-driven simulate_step
	player.position = Vector2(x, y)
	root.add_child(player)
	return player

func _build_world() -> void:
	_make_floor(300.0, 800.0)  # long floor under all ground tests (top y = 300)
	_make_floor(1400.0, 200.0) # baseline reference floor

	var zone_script := load("res://scripts/world/surface_modifier_zone.gd") as GDScript

	_ice_zone = _make_zone(zone_script, "ice")
	_ice_zone.force_x = 60.0
	_ice_zone.friction_scale = 0.22

	_belt_zone = _make_zone(zone_script, "conveyor")
	_belt_zone.force_x = 64.0

	_wind_zone = _make_zone(zone_script, "wind")
	_wind_zone.force_x = 120.0
	_wind_zone.wind_active = true

	_player_ice = _make_player(50.0, 300.0)
	_player_ice.add_modifier_zone(_ice_zone)

	_player_plain = _make_player(600.0, 300.0)

	_player_belt = _make_player(400.0, 300.0)
	_player_belt.add_modifier_zone(_belt_zone)

	_player_wind = _make_player(1200.0, 200.0) # airborne, no floor beneath
	_player_wind.add_modifier_zone(_wind_zone)

func _fail(message: String) -> void:
	print("FAIL: M17 — ", message)
	_ok = false

# ------------------------------------------------------------------ tests

func _run_tests() -> void:
	_test_ice_slippery()
	_test_conveyor_carry()
	_test_wind_push()
	if _ok:
		print("PASS: M17")
	else:
		print("FAIL: M17 assertions failed")
	quit(0 if _ok else 1)

func _test_ice_slippery() -> void:
	# Settle both players onto their floors, then launch at run speed.
	for i in range(4):
		_player_ice.simulate_step(STEP, {})
		_player_plain.simulate_step(STEP, {})
	_player_ice.velocity = Vector2(135.0, 0.0)
	_player_plain.velocity = Vector2(135.0, 0.0)
	for i in range(18): # 0.3s of no input
		_player_ice.simulate_step(STEP, {})
		_player_plain.simulate_step(STEP, {})
	var v_ice: float = _player_ice.velocity.x
	var v_plain: float = _player_plain.velocity.x
	if v_plain >= 80.0:
		_fail("plain-ground speed %f should have bled to < 80.0 in 0.3s" % v_plain)
	if v_ice - v_plain < 40.0:
		_fail("ice speed %f should retain far more momentum than plain %f" % [v_ice, v_plain])

func _test_conveyor_carry() -> void:
	for i in range(4): # settle onto the floor
		_player_belt.simulate_step(STEP, {})
	var x0: float = _player_belt.global_position.x
	for i in range(30): # 0.5s standing still on the belt
		_player_belt.simulate_step(STEP, {})
	var moved: float = _player_belt.global_position.x - x0
	if moved < 25.0:
		_fail("standing player should ride the belt >= 25px in 0.5s, moved %.1fpx" % moved)

func _test_wind_push() -> void:
	_player_wind.velocity = Vector2.ZERO
	for i in range(30): # 0.5s airborne with zero input in the gust
		_player_wind.simulate_step(STEP, {})
	if _player_wind.velocity.x < 40.0:
		_fail("wind should push airborne player to >= 40.0 px/s in 0.5s, got %f" % _player_wind.velocity.x)