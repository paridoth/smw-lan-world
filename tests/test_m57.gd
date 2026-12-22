extends SceneTree

## M57 headless test: CameraZone locked rooms + LAN-safe auto-scroll sections.

const STEP: float = 1.0 / 60.0
const ZONE_SCRIPT_PATH := "res://scripts/world/camera_zone.gd"
const DUMMY_SCRIPT_SRC := """
extends CharacterBody2D
var peer_id: int = 1
func apply_area_camera_limits(b: Rect2) -> void:
	var cam := get_node_or_null("Camera2D") as Camera2D
	if cam != null:
		cam.limit_left = int(b.position.x)
		cam.limit_top = int(b.position.y)
		cam.limit_right = int(b.end.x)
		cam.limit_bottom = int(b.end.y)
"""

var _ran: bool = false
var _frames: int = 0
var _started_count: int = 0
var _finished_count: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle one frame before building/verifying.
func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	_frames += 1
	if _frames < 2:
		return false
	_ran = true
	_run_tests()
	return true

# ------------------------------------------------------------------ helpers

func _fail(message: String) -> void:
	print("FAIL: M57 — ", message)
	_ok = false

func _make_zone(script: GDScript) -> Area2D:
	var zone := script.new() as Area2D
	root.add_child(zone)
	return zone

func _make_dummy_player(pos_x: float) -> CharacterBody2D:
	var src := GDScript.new()
	src.source_code = DUMMY_SCRIPT_SRC
	src.reload()
	var body := CharacterBody2D.new()
	body.set_script(src)
	var cam := Camera2D.new()
	cam.name = "Camera2D"
	body.add_child(cam)
	root.add_child(body)
	body.global_position = Vector2(pos_x, 300.0)
	return body

func _on_started() -> void:
	_started_count += 1

func _on_finished() -> void:
	_finished_count += 1

# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var zone_script: GDScript = load(ZONE_SCRIPT_PATH) as GDScript
	if zone_script == null:
		_fail("could not load camera_zone.gd")
		_finish()
		return

	# --- 1) Locked CameraZone (bonus room): limits clamp exactly to zone_bounds ---
	var locked := _make_zone(zone_script)
	locked.zone_id = "bonus_cave"
	locked.is_bonus_room = true
	locked.bonus_return_area = "hub_meadow"
	locked.zone_bounds = Rect2(320, 64, 640, 360)
	var locked_player := _make_dummy_player(400.0)
	var entered_ids: Array[int] = []
	locked.zone_entered_by_player.connect(func(peer_id: int, _b: Rect2) -> void: \
			entered_ids.append(peer_id))
	var limits: Rect2 = locked.trigger_enter(locked_player)
	if limits != locked.zone_bounds:
		_fail("locked zone trigger_enter should return zone_bounds, got " + str(limits))
	var cam := locked_player.get_node_or_null("Camera2D") as Camera2D
	if cam == null:
		_fail("dummy player has no Camera2D")
	else:
		if cam.limit_left != 320 or cam.limit_top != 64 or \
				cam.limit_right != 960 or cam.limit_bottom != 424:
			_fail("locked zone should clamp camera limits to zone_bounds exactly, got " + \
					str([cam.limit_left, cam.limit_top, cam.limit_right, cam.limit_bottom]))
	if entered_ids.size() != 1 or entered_ids[0] != 1:
		_fail("zone_entered_by_player should emit peer_id 1 once, got " + str(entered_ids))

	# --- 2) Auto-scroll CameraZone: start, drag trailing player, finish ---
	var scroll := _make_zone(zone_script)
	scroll.zone_id = "scroll_bridge"
	scroll.is_autoscroll = true
	scroll.zone_bounds = Rect2(0, 0, 1280, 360)
	scroll.viewport_width = 640.0
	scroll.autoscroll_speed = Vector2(64.0, 0.0)
	scroll.autoscroll_started.connect(_on_started)
	scroll.autoscroll_finished.connect(_on_finished)
	var runner := _make_dummy_player(200.0)
	# LAN-safe: first entry starts the scroll from zone_bounds.position.x
	var first_limits: Rect2 = scroll.trigger_enter(runner)
	if _started_count != 1:
		_fail("trigger_enter should emit autoscroll_started exactly once")
	if not scroll.autoscroll_active or scroll.autoscroll_done:
		_fail("autoscroll should be active and not done after trigger_enter")
	if first_limits.position.x != 0.0 or first_limits.size.x != 640.0:
		_fail("initial limits should be Rect2(0, y, 640, h), got " + str(first_limits))

	# Stepping 5.0s at 64 px/s advances the window to x=320 and pulls the
	# trailing player inside [336, 944].
	for i in range(int(round(5.0 / STEP))):
		scroll.step_autoscroll(STEP, [runner])
	if not is_equal_approx(scroll.scroll_window_x, 320.0):
		_fail("after 5.0s scroll_window_x should be 320, got " + str(scroll.scroll_window_x))
	var trailing := _make_dummy_player(100.0)
	scroll.step_autoscroll(STEP, [trailing])  # latecomer snaps inside window
	if runner.global_position.x < 336.0 or runner.global_position.x > 944.0:
		_fail("runner should be pulled into [336, 944], got x=" + str(runner.global_position.x))
	if trailing.global_position.x < 336.0 or trailing.global_position.x > 944.0:
		_fail("latecomer should snap inside [336, 944], got x=" + str(trailing.global_position.x))

	# Stepping another 6.0s reaches the end (window x=640) and finishes.
	for i in range(int(round(6.0 / STEP))):
		scroll.step_autoscroll(STEP, [runner, trailing])
	if not is_equal_approx(scroll.scroll_window_x, 640.0):
		_fail("final scroll_window_x should be 640, got " + str(scroll.scroll_window_x))
	if not scroll.autoscroll_done or scroll.autoscroll_active:
		_fail("autoscroll should be done and inactive at the end")
	if _finished_count != 1:
		_fail("autoscroll_finished should emit exactly once, got " + str(_finished_count))

	_finish()

func _finish() -> void:
	if _ok:
		print("PASS: M57")
		quit(0)
	else:
		quit(1)