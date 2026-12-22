extends SceneTree

var _ran: bool = false
var _frames: int = 0

func _initialize() -> void:
	pass

func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2 or _ran:
		return false
	_ran = true
	_run_tests()
	return true

func _run_tests() -> void:
	var ok: bool = _test_unlock_animations()
	if ok:
		print("PASS: M54")
		quit(0)
	else:
		quit(1)

func _test_unlock_animations() -> bool:
	var ok: bool = true

	var world_state = load("res://autoload/world_state.gd").new()
	root.add_child(world_state)

	var map = load("res://scripts/overworld/overworld_map.gd").new()
	root.add_child(map)
	map.build_default_starter_graph()

	# --- Bind WorldState: unlocks now auto-play route animations. ---
	map.bind_world_state(world_state)

	var started_events: Array[String] = []
	map.unlock_animation_started.connect(func(edge_key: String, style: String) -> void:
		started_events.append(edge_key + ":" + style))
	var finished_events: Array[String] = []
	map.unlock_animation_finished.connect(func(edge_key: String, style: String) -> void:
		finished_events.append(edge_key + ":" + style))

	# --- Unlocking sunlit_plains normal exit auto-starts the boulder anim. ---
	world_state.unlock_exit("sunlit_plains_1", "normal", 1)
	if map.active_unlock_anims.size() != 1:
		print("FAIL: unlock should start exactly one animation, got=", map.active_unlock_anims.size())
		ok = false
	var edge_key := "sunlit_plains->crystal_cavern"
	if not map.active_unlock_anims.has(edge_key):
		print("FAIL: expected animating edge [", edge_key, "], got keys=", map.active_unlock_anims.keys())
		ok = false
	if started_events.size() != 1 or started_events[0] != edge_key + ":boulder":
		print("FAIL: unlock_animation_started mismatch: ", started_events)
		ok = false

	# --- Halfway through (0.45s of a 0.9s anim) progress is strictly mid. ---
	map.step_unlock_animations(0.45)
	var target_edge: Dictionary = {}
	for edge in map.edges:
		if String(edge["from"]) == "sunlit_plains" and String(edge["to"]) == "crystal_cavern":
			target_edge = edge
	var progress: float = map.get_edge_reveal_progress(target_edge, world_state)
	if not (progress > 0.3 and progress < 0.7):
		print("FAIL: halfway progress should be within (0.3, 0.7), got=", progress)
		ok = false

	# --- After the remaining 0.55s the animation completes cleanly. ---
	map.step_unlock_animations(0.55)
	if not map.active_unlock_anims.is_empty():
		print("FAIL: animation should have finished after full duration")
		ok = false
	if finished_events.size() != 1 or finished_events[0] != edge_key + ":boulder":
		print("FAIL: unlock_animation_finished mismatch: ", finished_events)
		ok = false
	progress = map.get_edge_reveal_progress(target_edge, world_state)
	if progress != 1.0:
		print("FAIL: completed route should report reveal progress 1.0, got=", progress)
		ok = false

	root.remove_child(map)
	map.free()
	root.remove_child(world_state)
	world_state.free()
	return ok