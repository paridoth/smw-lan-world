extends SceneTree

## M30 headless test: live global Switch Palace unlock.
## Giant Yellow button in Area A must LIVE-unlock the dotted Yellow block in
## Area B (32768px away) while Green stays unsolid; re-stomp is idempotent.
## NOTE: --script runs lack global class names, so nodes are typed as Node/
## StaticBody2D and accessed via load()/get/set/dynamic calls.

const WORLD_OFFSET_X: float = 32768.0 # deterministic area B offset (AGENTS.md grid)

var _frame_count: int = 0
var _ran: bool = false # terminal guard (AGENTS.md headless-hang rule)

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
	print("FAIL: M30 — ", reason)
	quit(1)

func _new_block(palace_color: String, giant: bool) -> StaticBody2D:
	var block: StaticBody2D = (load("res://scripts/world/switch_palace_block.gd") as GDScript).new() as StaticBody2D
	block.set("palace_color", palace_color)
	block.set("is_giant_switch", giant)
	return block

# ------------------------------------------------------------------ tests

func _run_tests() -> void:
	var ws: Node = (load("res://autoload/world_state.gd") as GDScript).new() as Node
	ws.name = "TestWorldState"
	root.add_child(ws)
	ws.call("reset_state")

	var unlocks: Array = []
	ws.connect("switch_palace_unlocked", func(color_name: String, peer_id: int) -> void:
		unlocks.append([color_name, peer_id]))

	var area_a := Node2D.new()
	area_a.name = "AreaA"
	root.add_child(area_a)
	var area_b := Node2D.new()
	area_b.name = "AreaB"
	area_b.position = Vector2(WORLD_OFFSET_X, 0.0) # Area B lives 32768px away
	root.add_child(area_b)

	# Giant Yellow Switch Palace button in Area A.
	var giant := _new_block("yellow", true)
	giant.name = "GiantYellowButton"
	area_a.add_child(giant)
	giant.call("bind_world_state", ws)

	# Dotted blocks in Area B: Yellow (should unlock live) and Green (stays off).
	var yellow_block := _new_block("yellow", false)
	yellow_block.name = "YellowDotted"
	area_b.add_child(yellow_block)
	yellow_block.call("bind_world_state", ws)
	var green_block := _new_block("green", false)
	green_block.name = "GreenDotted"
	area_b.add_child(green_block)
	green_block.call("bind_world_state", ws)

	# --- Initially both dotted blocks are NOT solid.
	if bool(yellow_block.get("is_solid")) != false or int(yellow_block.collision_layer) != 0:
		_fail("yellow dotted block should start unsolid (layer 0)")
	if bool(green_block.get("is_solid")) != false or int(green_block.collision_layer) != 0:
		_fail("green dotted block should start unsolid (layer 0)")

	# --- Stomping the giant Yellow button LIVE-unlocks Area B's yellow block.
	if not bool(giant.call("stomp_giant_switch", 1, ws)):
		_fail("giant switch stomp should unlock yellow")
	if unlocks.size() != 1:
		_fail("switch_palace_unlocked should emit exactly once, got %d" % unlocks.size())
	else:
		var evt: Array = unlocks[0]
		if String(evt[0]) != "yellow" or int(evt[1]) != 1:
			_fail("switch_palace_unlocked payload wrong: %s" % str(evt))
	if bool(yellow_block.get("is_solid")) != true or int(yellow_block.collision_layer) != 1:
		_fail("stomping Area A button must LIVE-solidify Area B yellow block")
	if bool(green_block.get("is_solid")) != false or int(green_block.collision_layer) != 0:
		_fail("green block must remain unsolid after yellow unlock")

	# --- Re-stomp is idempotent.
	if bool(giant.call("stomp_giant_switch", 2, ws)):
		_fail("second stomp should return false (already unlocked)")
	if unlocks.size() != 1:
		_fail("idempotent stomp should not re-emit switch_palace_unlocked")

	for node in [area_a, area_b]:
		root.remove_child(node)
		node.free()
	ws.free()

	print("PASS: M30")
	quit(0)