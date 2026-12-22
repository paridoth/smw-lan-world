extends SceneTree

## M14 headless test: climbable vines / wire fences & flip panels.
## Verifies zone collision setup, entering/exiting climb state from input,
## fence traversal, zero-drift hover while holding position, jump-off velocity,
## and FlipPanel side flipping with cooldown blocking + signal emission.

const STEP: float = 1.0 / 60.0

var _frame_count: int = 0
var _ok: bool = true
var _ran: bool = false
var _player: Node2D = null   # Player.new() via load(), dispatched dynamically
var _vine: Node = null
var _fence: Node = null
var _panel: Node = null
var _flip_count: int = 0
var _last_flip_side: int = 99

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
	print("FAIL: M14 — ", message)
	_ok = false

func _neutral_input() -> Dictionary:
	return {"move_x": 0.0, "run": false, "jump_pressed": false, "jump_held": false,
			"spin_pressed": false, "up": false, "down": false, "interact_pressed": false}

func _on_panel_flipped(_p: Node, new_side: int) -> void:
	_flip_count += 1
	_last_flip_side = new_side

func _run_tests() -> void:
	_player = (load("res://scripts/player/player.gd") as GDScript).new()
	_player.name = "TestPlayer"
	root.add_child(_player)
	_player.global_position = Vector2(50000.0, 400.0)

	# --- 1) ClimbableZone setup: vine + fence areas on layer 128 ---
	_vine = (load("res://scripts/world/climbable_zone.gd") as GDScript).new()
	_vine.name = "TestVine"
	root.add_child(_vine)
	if _vine.collision_layer != 128:
		_fail("vine zone should sit on collision_layer 128, got " + str(_vine.collision_layer))
	if not (_vine as Area2D).monitoring:
		_fail("vine zone should have monitoring enabled")

	_fence = (load("res://scripts/world/climbable_zone.gd") as GDScript).new()
	_fence.name = "TestFence"
	_fence.set("zone_type", "fence")
	root.add_child(_fence)
	if _vine.collision_layer != 128 or _fence.collision_layer != 128:
		_fail("fence zone should sit on collision_layer 128, got " + str(_fence.collision_layer))

	_panel = (load("res://scripts/world/flip_panel.gd") as GDScript).new()
	_panel.name = "TestFlipPanel"
	root.add_child(_panel)
	if _panel.collision_layer != 128:
		_fail("flip panel should sit on collision_layer 128, got " + str(_panel.collision_layer))

	# --- 2) Overlapping a fence zone + pressing up enters climb state ---
	_player.set_climbable_overlap(true, "fence")
	var input := _neutral_input()
	input["up"] = true
	_player.simulate_step(STEP, input)
	if not bool(_player.get("is_climbing")):
		_fail("pressing up in a fence zone should set is_climbing == true")
	if _player.anim_state != "climb":
		_fail("anim_state should be 'climb' while climbing, got " + str(_player.anim_state))

	# --- 3) Climbing up for 0.5s moves the player upward (>= 30 px) ---
	var start_y: float = _player.global_position.y
	for i in range(30):
		_player.simulate_step(STEP, input)
	if start_y - _player.global_position.y < 30.0:
		_fail("climbing up for 0.5s should rise >= 30 px, rose " + str(start_y - _player.global_position.y))

	# --- 4) Moving right on a fence traverses horizontally (>= 30 px) ---
	var start_x: float = _player.global_position.x
	input["move_x"] = 1.0
	for i in range(30):
		_player.simulate_step(STEP, input)
	if _player.global_position.x - start_x < 30.0:
		_fail("moving right on a fence should advance >= 30 px, advanced " + str(_player.global_position.x - start_x))
	input["move_x"] = 0.0

	# --- 5) Releasing all keys holds position exactly (zero gravity drift) ---
	var hold_pos: Vector2 = _player.global_position
	for i in range(30):
		_player.simulate_step(STEP, _neutral_input())
	if _player.global_position != hold_pos:
		_fail("holding still while climbing should not drift, moved to " + str(_player.global_position))

	# --- 6) Pressing jump exits climb state with upward jump velocity ---
	var jump_input := _neutral_input()
	jump_input["jump_pressed"] = true
	_player.simulate_step(STEP, jump_input)
	if bool(_player.get("is_climbing")):
		_fail("jump while climbing should set is_climbing == false")
	if _player.velocity.y > -250.0:
		_fail("jump-off should impart velocity.y <= -250.0, got " + str(_player.velocity.y))

	# Leaving the zone clears climb state fully.
	_player.set_climbable_overlap(false, "fence")
	if int(_player.get("_climb_overlap_count")) != 0 or bool(_player.get("is_climbing")):
		_fail("exiting all climb zones should clear overlap count and climb state")

	# --- 7) FlipPanel flips fence_side 1 -> -1, emits signal, blocks repeat ---
	_panel.panel_flipped.connect(_on_panel_flipped)
	_player.is_climbing = true
	if not _panel.call("try_flip_player", _player):
		_fail("try_flip_player should succeed on a climbing player")
	if int(_player.get("fence_side")) != -1:
		_fail("flip panel should toggle fence_side to -1, got " + str(_player.get("fence_side")))
	if _flip_count != 1 or _last_flip_side != -1:
		_fail("panel_flipped should emit once with new_side -1 (count=%d side=%d)" % [_flip_count, _last_flip_side])
	if _panel.call("try_flip_player", _player):
		_fail("immediate repeat flip should be blocked by cooldown")

	# --- Cleanup ---
	for node in [_panel, _fence, _vine, _player]:
		if is_instance_valid(node) and node.get_parent() != null:
			node.get_parent().remove_child(node)
			node.free()

	if _ok:
		print("PASS: M14")
	else:
		print("FAIL: M14 assertions failed")
	quit(0 if _ok else 1)