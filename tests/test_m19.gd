extends SceneTree

## M19 headless test: power-up state machine & hitbox scaling.
## Verifies default small stance, super tall hitbox + signal, crouch shrink,
## the cape -> super -> small -> defeated damage cascade with invulnerability,
## and that teleport_to_area preserves the power state.

const STEP: float = 1.0 / 60.0

var _frame_count: int = 0
var _ran: bool = false
var _ok: bool = true
var _signal_events: Array[String] = []
var _player: CharacterBody2D = null
var _floor_body: StaticBody2D = null

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle before building/verifying.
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
	print("FAIL: M19 — ", message)
	_ok = false

func _on_power_changed(_peer_id: int, old_state: String, new_state: String) -> void:
	_signal_events.append(old_state + "->" + new_state)

func _run_tests() -> void:
	var player_script := load("res://scripts/player/player.gd") as GDScript
	if player_script == null:
		_fail("could not load res://scripts/player/player.gd")
		quit(1)
		return
	_player = player_script.new() as CharacterBody2D
	_player.name = "M19TestPlayer"
	root.add_child(_player)
	_player.configure(1, "Tester", Color("#e73b2f"), true)
	_player.power_state_changed.connect(_on_power_changed)

	# --- 1) Default state: small with the compact hitbox ---
	if String(_player.get("power_state")) != "small":
		_fail("default power_state should be 'small'")
	var default_box: Vector2 = _player.get_active_hitbox_size()
	if default_box.y != 14.0:
		_fail("default hitbox height should be 14.0, got " + str(default_box.y))
	if bool(_player.can_break_bricks()):
		_fail("small Mario should NOT break bricks")

	# --- 2) Super upgrade: tall hitbox, brick breaking, signal emitted ---
	_player.set_power_state("super")
	if String(_player.get("power_state")) != "super":
		_fail("set_power_state('super') should switch to 'super'")
	var super_box: Vector2 = _player.get_active_hitbox_size()
	if super_box.y != 26.0:
		_fail("super hitbox height should be 26.0, got " + str(super_box.y))
	if not bool(_player.can_break_bricks()):
		_fail("super Mario SHOULD break bricks")
	if _signal_events.size() != 1 or _signal_events[0] != "small->super":
		_fail("power_state_changed should have emitted 'small->super' once")

	# --- 3) Crouching while super shrinks the ACTIVE hitbox to 14 ---
	_floor_body = StaticBody2D.new()
	_floor_body.collision_layer = 1 # Layer 1: World
	var floor_shape := CollisionShape2D.new()
	var floor_rect := RectangleShape2D.new()
	floor_rect.size = Vector2(512.0, 32.0)
	floor_shape.shape = floor_rect
	floor_shape.position = Vector2(0.0, 16.0) # top surface at y = 0
	_floor_body.add_child(floor_shape)
	root.add_child(_floor_body)
	_player.global_position = Vector2(0.0, -64.0)
	var landed: bool = false
	for i in range(30):
		_player.simulate_step(STEP, {})
		if _player.is_on_floor():
			landed = true
			break
	if not landed:
		_fail("test player should settle onto the temporary floor")
	if _player.get_active_hitbox_size().y != 26.0:
		_fail("standing super on floor should be 26.0 tall pre-crouch")
	_player.simulate_step(STEP, {"down": true})
	if not bool(_player.get("is_crouching")):
		_fail("down-press on floor should set is_crouching")
	var crouch_box: Vector2 = _player.get_active_hitbox_size()
	if crouch_box.y != 14.0:
		_fail("crouched super active hitbox should be 14.0 tall, got " + str(crouch_box.y))
	_player.simulate_step(STEP, {})
	if _player.get_active_hitbox_size().y != 26.0:
		_fail("releasing down should restore the 26.0-tall super hitbox")

	# --- 4) Damage cascade: cape -> super -> small -> defeated ---
	_player.set_power_state("cape")
	var result_one: String = _player.take_damage()
	if result_one != "downgraded" or String(_player.get("power_state")) != "super":
		_fail("cape damage should 'downgrade' to super, got '" + result_one \
				+ "' / " + String(_player.get("power_state")))
	if float(_player.get("invuln_timer")) <= 0.0:
		_fail("damage downgrade should grant invulnerability")
	var result_two: String = _player.take_damage()
	if result_two != "ignored":
		_fail("immediate second hit during invuln should be 'ignored', got '" + result_two + "'")
	_player.set("invuln_timer", 0.0)
	var result_three: String = _player.take_damage()
	if result_three != "downgraded" or String(_player.get("power_state")) != "small":
		_fail("post-invuln hit should 'downgrade' super to small, got '" + result_three \
				+ "' / " + String(_player.get("power_state")))
	_player.set("invuln_timer", 0.0)
	var result_four: String = _player.take_damage()
	if result_four != "defeated" or not bool(_player.get("is_dead")):
		_fail("small-Mario hit should 'defeat' the player, got '" + result_four + "'")

	# --- 5) Warps preserve the power state (fire stays fire) ---
	_player.set("is_dead", false)
	_player.set_power_state("fire")
	_player.teleport_to_area("area_test", Vector2(32768.0, 0.0), Rect2(Vector2.ZERO, Vector2(2560.0, 1440.0)))
	if String(_player.get("power_state")) != "fire":
		_fail("teleport_to_area should preserve 'fire' power_state, got '" \
				+ String(_player.get("power_state")) + "'")

	# --- Cleanup ---
	root.remove_child(_player)
	_player.free()
	if is_instance_valid(_floor_body):
		root.remove_child(_floor_body)
		_floor_body.free()

	if _ok:
		print("PASS: M19")
	else:
		print("FAIL: M19 assertions failed")
	quit(0 if _ok else 1)