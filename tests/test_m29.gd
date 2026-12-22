extends SceneTree

## M29 headless test: ON/OFF switch + dotted block toggles.
## Verifies the static per-area state registry, DottedBlock live
## solidify/open (red active_when_on vs blue), hit_from_below cooldown, and
## the state_toggled signal.
## NOTE: global class names are not available to --script runs, so nodes are
## typed as StaticBody2D/Node and accessed dynamically via load()/get/set.

const STEP: float = 1.0 / 60.0

var _frame_count: int = 0
var _ran: bool = false # terminal guard (AGENTS.md headless-hang rule)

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
	print("FAIL: M29 — ", reason)
	quit(1)

func _new_dotted_block(active_when_on: bool) -> StaticBody2D:
	var block: StaticBody2D = (load("res://scripts/world/dotted_block.gd") as GDScript).new() as StaticBody2D
	block.set("active_when_on", active_when_on)
	return block

# ------------------------------------------------------------------ tests

func _run_tests() -> void:
	OnOffSwitchReset("hub_meadow")

	var area := Node.new()
	area.name = "M29Area"
	root.add_child(area)

	var switch_node: StaticBody2D = (load("res://scripts/world/on_off_switch.gd") as GDScript).new() as StaticBody2D
	switch_node.set("area_id", "hub_meadow")
	switch_node.name = "TestSwitch"
	area.add_child(switch_node)

	var red_block := _new_dotted_block(true)   # Red ON-block
	red_block.name = "RedBlock"
	area.add_child(red_block)
	var blue_block := _new_dotted_block(false) # Blue OFF-block
	blue_block.name = "BlueBlock"
	area.add_child(blue_block)

	if int(switch_node.collision_layer) != 1 or int(switch_node.collision_mask) != 0:
		_fail("switch should be World layer 1 with mask 0")

	# Initially ON (registry defaults to true).
	var toggled: Array = []
	switch_node.connect("state_toggled", func(a_id: String, is_on: bool, pid: int) -> void:
		toggled.append([a_id, is_on, pid]))

	# --- Initially ON: red solid, blue open.
	if OnOffIsOn("hub_meadow") != true:
		_fail("hub_meadow should start ON by default")
	if bool(red_block.get("is_solid")) != true or int(red_block.collision_layer) != 1:
		_fail("red block should be solid on ON (layer 1)")
	if bool(blue_block.get("is_solid")) != false or int(blue_block.collision_layer) != 0:
		_fail("blue block should be open on ON (layer 0)")

	# --- Hit flips to OFF.
	if not bool(switch_node.call("hit_from_below", 1, area)):
		_fail("first hit_from_below should toggle")
		return
	if OnOffIsOn("hub_meadow") != false:
		_fail("state should flip to OFF after hit")
	if bool(red_block.get("is_solid")) != false or int(red_block.collision_layer) != 0:
		_fail("red block should open on OFF (layer 0)")
	if bool(blue_block.get("is_solid")) != true or int(blue_block.collision_layer) != 1:
		_fail("blue block should solidify on OFF (layer 1)")
	if toggled.size() != 1:
		_fail("state_toggled should emit exactly once")
	else:
		var evt: Array = toggled[0]
		if String(evt[0]) != "hub_meadow" or bool(evt[1]) != false or int(evt[2]) != 1:
			_fail("state_toggled payload wrong: %s" % str(evt))

	# --- Immediate second hit blocked by cooldown.
	if bool(switch_node.call("hit_from_below", 1, area)):
		_fail("second immediate hit should be refused by cooldown")

	# --- Step past the 0.25s cooldown; flip back to ON.
	var elapsed := 0.0
	while float(switch_node.get("_cooldown")) > 0.0 and elapsed < 1.0:
		switch_node.call("_physics_process", STEP)
		elapsed += STEP
	if not bool(switch_node.call("hit_from_below", 2, area)):
		_fail("hit should work again after cooldown stepped %.3fs" % elapsed)
	if OnOffIsOn("hub_meadow") != true:
		_fail("state should flip back to ON")
	if bool(red_block.get("is_solid")) != true or int(red_block.collision_layer) != 1:
		_fail("red block solid again after second toggle")
	if bool(blue_block.get("is_solid")) != false or int(blue_block.collision_layer) != 0:
		_fail("blue block open again after second toggle")
	if toggled.size() != 2:
		_fail("state_toggled should have fired twice total")

	root.remove_child(area)
	area.free()

	print("PASS: M29")
	quit(0)

# Static registry access without class_name (unavailable to --script runs).
func OnOffIsOn(p_area: String) -> bool:
	var script := load("res://scripts/world/on_off_switch.gd") as GDScript
	return bool(script.area_states.get(p_area, true))

func OnOffSwitchReset(p_area: String) -> void:
	var script := load("res://scripts/world/on_off_switch.gd") as GDScript
	script.area_states[p_area] = true