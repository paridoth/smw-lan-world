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
	var ok: bool = _test_overworld_map()
	if ok:
		print("PASS: M52")
		quit(0)
	else:
		quit(1)

func _test_overworld_map() -> bool:
	var ok: bool = true

	var world_state = load("res://autoload/world_state.gd").new()
	root.add_child(world_state)

	var map = load("res://scripts/overworld/overworld_map.gd").new()
	root.add_child(map)
	map.build_default_starter_graph()

	# --- Graph shape ---
	if map.nodes.size() != 4:
		print("FAIL: starter graph should have exactly 4 nodes, got=", map.nodes.size())
		ok = false

	# --- Movement from hub_meadow ---
	var move_events: Array[String] = []
	map.player_moved_to_node.connect(func(peer_id: int, node_id: String) -> void:
		move_events.append(str(peer_id) + ":" + node_id))
	if not map.place_player(1, "hub_meadow"):
		print("FAIL: place_player on hub_meadow should succeed")
		ok = false
	var target: String = map.try_move_player(1, "right", world_state)
	if target != "sunlit_plains":
		print("FAIL: right from hub_meadow should reach sunlit_plains, got='", target, "'")
		ok = false

	# Locked routes before any exits are unlocked.
	if map.try_move_player(1, "right", world_state) != "":
		print("FAIL: crystal_cavern route should be LOCKED before normal exit unlock")
		ok = false
	if map.try_move_player(1, "up", world_state) != "":
		print("FAIL: sky_bridges route should be LOCKED before secret exit unlock")
		ok = false

	# --- Normal exit unlock opens crystal_cavern only ---
	world_state.unlock_exit("sunlit_plains_1", "normal", 1)
	target = map.try_move_player(1, "right", world_state)
	if target != "crystal_cavern":
		print("FAIL: normal exit should unlock crystal_cavern move, got='", target, "'")
		ok = false
	# Move back so the secret route test can run from sunlit_plains.
	map.place_player(1, "sunlit_plains")
	if map.try_move_player(1, "up", world_state) != "":
		print("FAIL: sky_bridges should still be LOCKED after only normal exit unlock")
		ok = false

	# --- Secret exit unlock opens sky_bridges ---
	world_state.unlock_exit("sunlit_plains_1", "secret", 1)
	target = map.try_move_player(1, "up", world_state)
	if target != "sky_bridges":
		print("FAIL: secret exit should unlock sky_bridges move, got='", target, "'")
		ok = false

	# --- Stage entry request from current node ---
	var entry_events: Array[String] = []
	map.stage_entry_requested.connect(func(peer_id: int, stage_id: String) -> void:
		entry_events.append(str(peer_id) + ":" + stage_id))
	var stage_id: String = map.request_enter_current_stage(1)
	if stage_id == "":
		print("FAIL: request_enter_current_stage should return a stage id")
		ok = false
	elif entry_events.size() != 1 or entry_events[0] != "1:" + stage_id:
		print("FAIL: stage_entry_requested signal mismatch: ", entry_events)
		ok = false

	root.remove_child(map)
	map.free()
	root.remove_child(world_state)
	world_state.free()
	return ok