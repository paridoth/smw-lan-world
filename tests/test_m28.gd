extends SceneTree

## M28 headless test: blue & silver P-Switch mechanics.
## Verifies PSwitch inherits Carryable (pick up / drop), blue press swaps
## coins into blocks and blocks into coins, expiry reverts everything, and
## silver presses convert active enemies into silver coins.
## NOTE: global class names are not available to --script runs, so P-Switch
## nodes are typed as CharacterBody2D and accessed dynamically.

const STEP: float = 1.0 / 60.0
const ACTIVE_DURATION := 9.0

var _frame_count: int = 0
var _ran: bool = false # terminal guard (AGENTS.md headless-hang rule)
var _player: Node2D = null

# ------------------------------------------------------------------ frame runner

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

# ------------------------------------------------------------------ helpers

func _fail(reason: String) -> void:
	print("FAIL: M28 — ", reason)
	quit(1)

func _new_p_switch(color: String) -> CharacterBody2D:
	var ps := (load("res://scripts/world/p_switch.gd") as GDScript).new() as CharacterBody2D
	ps.set("switch_color", color)
	return ps

# ------------------------------------------------------------------ tests

func _run_tests() -> void:
	_test_carryable_inheritance()
	_test_blue_swap_and_revert()
	_test_silver_conversion()
	print("PASS: M28")
	quit(0)

func _test_carryable_inheritance() -> void:
	_player = (load("res://scripts/player/player.gd") as GDScript).new() as Node2D
	_player.name = "TestPlayer"
	_player.call("set", "is_local_player", false) # drive manually, no input polling
	root.add_child(_player)
	_player.global_position = Vector2(1000.0, 400.0)

	var ps := _new_p_switch("blue")
	ps.name = "TestPSwitch"
	root.add_child(ps)
	ps.global_position = _player.global_position
	ps.set_physics_process(false) # step manually for determinism

	if not (ps.has_method("pick_up") and ps.has_method("release") \
			and ps.has_method("step_carryable")):
		_fail("blue PSwitch should inherit Carryable API")
	if String(ps.get("item_type")) != "p_switch" or bool(ps.get("slides_on_kick")):
		_fail("PSwitch should configure item_type='p_switch', slides_on_kick=false")
	if int(ps.collision_layer) != 64:
		_fail("P-Switch should start on Carryable layer 7 (64)")

	if not bool(_player.call("try_pickup_item", ps)):
		_fail("Player should pick up the P-switch")
		return
	if String(ps.get("state")) != "carried":
		_fail("PSwitch state should be 'carried' after pickup")
	if bool(ps.call("press_switch", 1)):
		_fail("pressing a carried P-switch should be refused")
	var mode := String(_player.call("release_carried_item", true, false))
	if mode != "drop" or String(ps.get("state")) != "idle":
		_fail("P-switch should drop back to idle state")

func _test_blue_swap_and_revert() -> void:
	var area := Node2D.new()
	area.name = "BlueArea"
	root.add_child(area)

	var coin: Area2D = (load("res://scripts/world/coin_pickup.gd") as GDScript).new()
	coin.name = "BlueCoin"
	area.add_child(coin)
	var brick: StaticBody2D = (load("res://scripts/world/brick_block.gd") as GDScript).new()
	brick.name = "BlueBrick"
	area.add_child(brick)

	var ps := _new_p_switch("blue")
	ps.name = "BlueSwitch"
	root.add_child(ps)
	ps.set_physics_process(false)

	var activated_seen: Array[bool] = [false]
	var activated_dur: Array[float] = [0.0]
	ps.connect("activated", func(_c: String, _pid: int, dur: float) -> void:
		activated_seen[0] = true
		activated_dur[0] = dur)

	if not bool(ps.call("press_switch", 1, area)):
		_fail("blue press_switch should be accepted")
		return
	if bool(ps.get("is_pressed")) != true \
			or absf(float(ps.get("active_timer")) - ACTIVE_DURATION) > 0.001:
		_fail("press should arm the ACTIVE_DURATION timer")
	if activated_seen[0] != true or absf(activated_dur[0] - ACTIVE_DURATION) > 0.001:
		_fail("activated signal not emitted with duration")
	if bool(ps.call("press_switch", 2)):
		_fail("double-pressing an active P-switch should be refused")

	# Coin solidifies into a temporary block; brick becomes pass-through.
	if coin.get_meta("p_swapped_solid") != true or coin.monitoring != false:
		_fail("coin not swapped into solid block (meta/monitoring wrong)")
	if brick.get_meta("p_swapped_coin") != true or int(brick.collision_layer) != 0:
		_fail("brick not swapped into pass-through coin state")

	# Step past 9.0s: everything reverts cleanly and expired fires.
	var expired_seen: Array[bool] = [false]
	ps.expired.connect(func(_c: String) -> void: expired_seen[0] = true)
	var elapsed := 0.0
	while bool(ps.get("is_pressed")) and elapsed < 9.2:
		ps.call("step_p_switch", STEP)
		elapsed += STEP
	if elapsed <= ACTIVE_DURATION or elapsed > ACTIVE_DURATION + 0.2:
		_fail("timer should expire after ACTIVE_DURATION, stepped %.3f" % elapsed)
	if expired_seen[0] != true:
		_fail("expired signal not emitted on timer expiry")
	if coin.has_meta("p_swapped_solid") or coin.monitoring != true:
		_fail("coin not reverted to normal collectible state after expiry")
	if brick.has_meta("p_swapped_coin") or int(brick.collision_layer) != 1:
		_fail("brick not restored to solid World layer-1 after expiry")
	if float(ps.get("active_timer")) > 0.0:
		_fail("active_timer should be exhausted after expiry")

	root.remove_child(ps)
	ps.free()
	root.remove_child(area)
	area.free()

func _test_silver_conversion() -> void:
	var area := Node2D.new()
	area.name = "SilverArea"
	root.add_child(area)

	var enemies: Array[CharacterBody2D] = []
	for i in range(2):
		var enemy: CharacterBody2D = (load("res://scripts/world/test_enemy.gd") as GDScript).new()
		enemy.name = "SilverEnemy%d" % i
		area.add_child(enemy)
		enemies.append(enemy)

	var ps := _new_p_switch("silver")
	ps.name = "SilverSwitch"
	root.add_child(ps)
	ps.set_physics_process(false)

	if not bool(ps.call("press_switch", 1, area)):
		_fail("silver press_switch should be accepted")
		return
	if int(ps.get("_silver_coins_spawned")) != 2:
		_fail("silver switch should convert both enemies (%d)" \
				% int(ps.get("_silver_coins_spawned")))
	for enemy in enemies:
		if bool(enemy.get("is_defeated")) != true or enemy.visible != false:
			_fail("silver conversion should defeat & hide the enemy")
		if enemy.get_meta("silver_coin_converted", null) != true:
			_fail("enemy not tagged silver_coin_converted")

	root.remove_child(ps)
	ps.free()
	root.remove_child(area)
	area.free()