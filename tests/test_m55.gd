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
	var ok: bool = _test_router()
	if ok:
		print("PASS: M55")
		quit(0)
	else:
		quit(1)

func _test_router() -> bool:
	var ok: bool = true

	var router_node: Node = load("res://scripts/overworld/overworld_router.gd").new()
	root.add_child(router_node)

	var world_state: Node = load("res://autoload/world_state.gd").new()
	root.add_child(world_state)

	# --- Default sub-maps registered ---
	router_node.build_default_submaps(root)
	var maps: Dictionary = router_node.maps
	if maps.size() != 3 or not maps.has("main_overworld") \
			or not maps.has("star_road") or not maps.has("special_world"):
		print("FAIL: build_default_submaps should register 3 sub-maps, got ", maps.keys())
		ok = false

	# --- P1 and P2 start on main_overworld ---
	router_node.place_player_on_submap(1, "main_overworld", "hub_meadow")
	router_node.place_player_on_submap(2, "main_overworld", "hub_meadow")
	if router_node.get_player_submap(1) != "main_overworld" \
			or router_node.get_player_submap(2) != "main_overworld":
		print("FAIL: P1/P2 should start on main_overworld")
		ok = false

	# Capture submap_changed events.
	var events: Array[String] = []
	router_node.submap_changed.connect(func(peer_id: int, from_map: String, to_map: String, target: String) -> void:
		events.append(str(peer_id) + ":" + from_map + "->" + to_map + ":" + target))

	# P1 steps onto the Star Warp tile (right edge of hub_meadow).
	var main_map: Node2D = maps["main_overworld"]
	var target_node: String = main_map.call("try_move_player", 1, "right", world_state)
	if target_node != "warp_tile":
		print("FAIL: P1 should be able to step onto warp_tile from hub_meadow, got '", target_node, "'")
		ok = false

	# Only P1 warps; P2 stays on main_overworld.
	var res: Dictionary = router_node.try_star_warp(1, world_state)
	if String(res.get("map_id", "")) != "star_road" or String(res.get("node_id", "")) != "star_entry":
		print("FAIL: warp_tile should move P1 to star_road:star_entry, got ", res)
		ok = false
	if events.size() != 1 or events[0] != "1:main_overworld->star_road:star_entry":
		print("FAIL: submap_changed mismatch, events=", events)
		ok = false
	var star_map: Node2D = maps["star_road"]
	if not (star_map.get("player_nodes") as Dictionary).has(1):
		print("FAIL: P1 should have been removed from main_overworld player_nodes")
		ok = false
	if router_node.get_player_submap(2) != "main_overworld":
		print("FAIL: P2 should still be browsing main_overworld")
		ok = false

	# --- star_road -> special_world is locked until star_road_5 secret exit ---
	star_map.call("try_move_player", 1, "right", world_state) # entry -> secret_gate
	if router_node.can_use_star_warp("star_road", "secret_gate", world_state):
		print("FAIL: special_world warp should be LOCKED before star_road_5 secret exit")
		ok = false
	if not router_node.try_star_warp(1, world_state).is_empty():
		print("FAIL: locked warp should return {}")
		ok = false

	# --- Unlock the secret exit; warp opens, and bidirectional warp returns ---
	world_state.call("unlock_exit", "star_road_5", "secret", 1)
	if not router_node.can_use_star_warp("star_road", "secret_gate", world_state):
		print("FAIL: special_world warp should be OPEN after star_road_5 secret exit")
		ok = false
	res = router_node.try_star_warp(1, world_state)
	if String(res.get("map_id", "")) != "special_world" or String(res.get("node_id", "")) != "special_gate":
		print("FAIL: unlocked warp should move P1 to special_world:special_gate, got ", res)
		ok = false
	if router_node.get_player_submap(1) != "special_world":
		print("FAIL: player_submaps[1] should be special_world, got '", router_node.get_player_submap(1), "'")
		ok = false

	# Bidirectional warp back from special_world -> star_road.
	res = router_node.try_star_warp(1, world_state)
	if String(res.get("map_id", "")) != "star_road" or String(res.get("node_id", "")) != "secret_gate":
		print("FAIL: bidirectional warp should return P1 to star_road:secret_gate, got ", res)
		ok = false
	if events.size() != 3:
		print("FAIL: expected 3 submap_changed events total, got ", events.size())
		ok = false

	root.remove_child(router_node)
	router_node.free()
	root.remove_child(world_state)
	world_state.free()
	return ok