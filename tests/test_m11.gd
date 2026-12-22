extends SceneTree

## M11 headless test: SMW-faithful slopes & crouch-slide.
## Verifies walking up a 45° slope, slide-acceleration downhill while holding
## down, and slide-tackling a TestEnemy without getting hurt.

const STEP: float = 1.0 / 60.0

var _frame_count: int = 0
var _ok: bool = true
var _ran: bool = false
var _player = null  # Player.new() via load(); methods dispatched dynamically
var _enemy = null   # TestEnemy.new() via load()
var _arena_nodes: Array[Node] = []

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
	_run_tests()
	return true

func _fail(message: String) -> void:
	print("FAIL: M11 — ", message)
	_ok = false

func _neutral_input() -> Dictionary:
	return {"move_x": 0.0, "run": false, "jump_pressed": false, "jump_held": false,
			"spin_pressed": false, "down": false, "interact_pressed": false}

# ------------------------------------------------------------------ test arena

func _add_body(points_or_rect: Variant) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	_arena_nodes.append(body)
	if points_or_rect is PackedVector2Array:
		var poly := CollisionPolygon2D.new()
		poly.polygon = points_or_rect as PackedVector2Array
		body.add_child(poly)
	else:
		var rect: Rect2 = points_or_rect
		var shape := CollisionShape2D.new()
		var rect_shape := RectangleShape2D.new()
		rect_shape.size = rect.size
		shape.shape = rect_shape
		shape.position = rect.get_center()
		body.add_child(shape)
	return body

func _build_arena() -> void:
	# Flat runway, top surface at y=480 (x 128..728).
	_add_body(Rect2(128.0, 480.0, 600.0, 64.0))
	# High plateau capping the slope's crest (x 0..64, top at y=416).
	_add_body(Rect2(-96.0, 416.0, 160.0, 128.0))
	# 45° slope: rise 64px over run 64px (crest at x=64,y=416 down to x=128,y=480).
	_add_body(PackedVector2Array([
		Vector2(64.0, 416.0), Vector2(128.0, 480.0),
		Vector2(128.0, 544.0), Vector2(64.0, 544.0)
	]))

func _spawn_player_and_enemy() -> void:
	_player = (load("res://scripts/player/player.gd") as GDScript).new()
	_player.name = "TestPlayer"
	root.add_child(_player)
	_player.configure(1, "Tester", Color("#e73b2f"), true)

	_enemy = (load("res://scripts/world/test_enemy.gd") as GDScript).new()
	_enemy.name = "TestEnemy"
	_enemy.facing = 1  # patrol away from the test lane so contacts stay manual
	_enemy.position = Vector2(680.0, 480.0)
	root.add_child(_enemy)

# ------------------------------------------------------------------ assertions

func _run_tests() -> void:
	_build_arena()
	_spawn_player_and_enemy()

	# Settle onto the flat runway at the bottom of the slope.
	_player.global_position = Vector2(240.0, 460.0)
	for i in range(30):
		_player.simulate_step(STEP, _neutral_input())
	if not _player.is_on_floor():
		_fail("player should be resting on the flat runway")

	# --- 1) Walking up the 45° slope climbs >= 40px while staying grounded ---
	var start_y: float = _player.global_position.y
	var min_y: float = start_y
	var stayed_on_floor: bool = true
	for i in range(240):
		# Stop once we've climbed >= 48px up the 64px slope so the player never
		# launches airborne off the top crest.
		if start_y - min_y >= 48.0:
			break
		var input := _neutral_input()
		input["move_x"] = -1.0
		input["run"] = true
		_player.simulate_step(STEP, input)
		min_y = minf(min_y, _player.global_position.y)
		if _player.velocity.x < -5.0 and not _player.is_on_floor():
			stayed_on_floor = false
	var climb: float = start_y - min_y
	if climb < 40.0:
		_fail("walking up the slope should climb >= 40px, got " + str(climb))
	if not stayed_on_floor:
		_fail("player lost floor contact while climbing the slope")

	# --- 2) Holding down on the 45° slope slides & accelerates downhill ---
	_player.velocity = Vector2.ZERO
	_player.global_position = Vector2(80.0, 432.0)  # just above the slope surface
	var saw_slide: bool = false
	var saw_fast_slide: bool = false
	for i in range(60):
		var input := _neutral_input()
		input["down"] = true
		_player.simulate_step(STEP, input)
		if _player.is_sliding:
			saw_slide = true
			if absf(_player.velocity.x) >= 90.0:
				saw_fast_slide = true
				break
	if not saw_slide:
		_fail("holding down on the slope should set is_sliding == true")
	if not saw_fast_slide:
		_fail("slide downhill should reach absf(velocity.x) >= 90.0, last was " + str(absf(_player.velocity.x)))

	# --- 3) Slide-tackling an enemy defeats it without hurting the player ---
	_player.is_sliding = true
	var result: String = _enemy.resolve_player_contact(_player)
	if result != "slide_defeated":
		_fail("resolve_player_contact while sliding should return 'slide_defeated', got '" + result + "'")
	if not _enemy.is_defeated:
		_fail("sliding into the enemy should defeat it")
	if _player.is_dead:
		_fail("sliding into the enemy must NOT hurt the player")

	# --- Cleanup ---
	for node in _arena_nodes:
		root.remove_child(node)
		node.free()
	if is_instance_valid(_player):
		root.remove_child(_player)
		_player.free()
	if is_instance_valid(_enemy):
		root.remove_child(_enemy)
		_enemy.free()

	if _ok:
		print("PASS: M11")
	else:
		print("FAIL: M11 assertions failed")
	quit(0 if _ok else 1)