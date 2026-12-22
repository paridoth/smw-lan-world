extends SceneTree

## M27 headless test: TurnBlock spin/shatter lifecycle + SpecialBlock
## multi-coin, invisible, and vine-block behaviors.

var _ran: bool = false  # terminal guard (AGENTS.md headless-hang rule)
var _finished: bool = false

# ------------------------------------------------------------------ frame runner

func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	_run_tests()
	return true

# ------------------------------------------------------------------ tests

func _run_tests() -> void:
	_test_turn_block()
	_test_multi_coin_block()
	_test_invisible_block()
	_test_vine_block()
	print("PASS: M27")
	quit(0)

func _test_turn_block() -> void:
	var tb: StaticBody2D = (load("res://scripts/world/turn_block.gd") as GDScript).new()
	root.add_child(tb)
	if tb.state != "solid" or tb.collision_layer != 1:
		_fail("TurnBlock initial state not solid/layer-1")

	if not tb.hit_from_below(1):
		_fail("TurnBlock hit_from_below returned false on solid block")
	if tb.state != "spinning" or tb.collision_layer != 0:
		_fail("TurnBlock did not enter spinning pass-through state")
	if absf(tb.spin_timer - 3.2) > 0.001:
		_fail("TurnBlock spin_timer not initialized to SPIN_DURATION")

	tb.step_turn_block(3.3)
	if tb.state != "solid" or tb.collision_layer != 1:
		_fail("TurnBlock did not revert to solid layer-1 after SPIN_DURATION")

	if not tb.hit_by_spin_jump(1, true):
		_fail("TurnBlock spin-jump on solid block returned false")
	if tb.state != "shattered" or tb.visible != false:
		_fail("TurnBlock not shattered/hidden after spin-jump")
	if tb.hit_from_below(2) or tb.hit_by_spin_jump(2, true):
		_fail("Shattered TurnBlock still accepts hits")
	root.remove_child(tb)
	tb.free()

func _test_multi_coin_block() -> void:
	var sb: StaticBody2D = (load("res://scripts/world/special_block.gd") as GDScript).new()
	sb.block_type = "multi_coin"
	root.add_child(sb)

	for i in range(1, 10):
		if not sb.hit_from_below(1):
			_fail("Multi-coin block rejected hit %d before depletion" % i)
	if sb.is_depleted != false:
		_fail("Multi-coin block depleted at only 9 coins")
	if not sb.hit_from_below(1):
		_fail("Multi-coin block rejected the 10th coin hit")
	if sb.is_depleted != true or sb.coins_dispensed != 10:
		_fail("Multi-coin block not depleted after 10 coins")
	if sb.hit_from_below(1):
		_fail("Depleted multi-coin block still dispenses")
	root.remove_child(sb)
	sb.free()

	var sb2: StaticBody2D = (load("res://scripts/world/special_block.gd") as GDScript).new()
	sb2.block_type = "multi_coin"
	root.add_child(sb2)
	sb2.hit_from_below(1)
	sb2.step_block(4.1)
	if sb2.is_depleted != true:
		_fail("Multi-coin block did not deplete on timer expiry")
	root.remove_child(sb2)
	sb2.free()

func _test_invisible_block() -> void:
	var sb: StaticBody2D = (load("res://scripts/world/special_block.gd") as GDScript).new()
	sb.block_type = "invisible"
	root.add_child(sb)

	if sb.visible != false or sb.is_revealed != false or sb.collision_layer != 0:
		_fail("Invisible block not hidden/pass-through at rest")

	var got_revealed: Array[bool] = [false]
	sb.revealed.connect(func(_pid: int) -> void: got_revealed[0] = true)
	if not sb.hit_from_below(1):
		_fail("Invisible block hit_from_below returned false")
	if sb.visible != true or sb.is_revealed != true or sb.collision_layer != 1:
		_fail("Invisible block did not solidify/reveal on hit")
	if got_revealed[0] != true:
		_fail("revealed signal not emitted for invisible block")
	root.remove_child(sb)
	sb.free()

func _test_vine_block() -> void:
	var sb: StaticBody2D = (load("res://scripts/world/special_block.gd") as GDScript).new()
	sb.block_type = "vine"
	root.add_child(sb)
	sb.position = Vector2(100.0, 100.0)

	var grown: Array[bool] = [false]
	sb.vine_grown.connect(func(_node: Node) -> void: grown[0] = true)
	if not sb.hit_from_below(1):
		_fail("Vine block hit_from_below returned false")
	if grown[0] != true or sb.spawned_vine == null:
		_fail("vine_grown signal not emitted / spawned_vine unset")
	var zone := sb.spawned_vine as Area2D
	if zone == null:
		_fail("spawned vine is not an Area2D in the tree")
		return
	if str(zone.get("zone_type")) != "vine" or int(zone.collision_layer) != 128:
		_fail("vine ClimbableZone wrong type/layer")
	var expected_y: float = 100.0 - 128.0 * 0.5 - 8.0
	if absf(zone.global_position.y - expected_y) > 0.5 \
			or absf(zone.global_position.x - 100.0) > 0.5:
		_fail("vine spawned above block at wrong position")
	root.remove_child(sb)
	sb.free()

# ------------------------------------------------------------------ finish

func _fail(reason: String) -> void:
	print("FAIL: M27 — ", reason)
	quit(1)