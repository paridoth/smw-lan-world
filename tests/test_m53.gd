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
	var ok: bool = _test_friend_pins_and_warp()
	if ok:
		print("PASS: M53")
		quit(0)
	else:
		quit(1)

## Builds a Node whose request_area_warp() records its arguments.
func _make_stub_network_manager() -> Node:
	var stub := Node.new()
	var script := GDScript.new()
	script.source_code = "extends Node\nvar calls: Array = []\nfunc request_area_warp(area_id: String, spawn_name: String) -> void:\n\tcalls.append([area_id, spawn_name])\n"
	script.reload()
	stub.set_script(script)
	return stub

func _test_friend_pins_and_warp() -> bool:
	var ok: bool = true

	var map = load("res://scripts/overworld/overworld_map.gd").new()
	root.add_child(map)
	# Minimal test graph: hub + one stage node.
	map.add_map_node("hub_meadow", "Hub Meadow", Vector2(80.0, 180.0), "", "hub", false, true)
	map.add_map_node("crystal_cavern", "Crystal Cavern", Vector2(400.0, 180.0), "crystal_cavern", "stage")

	# --- sync_friend_pins from a NetworkManager.players style dict ---
	var players: Dictionary = {
		1: {"name": "P1", "color": Color.RED, "area_id": "hub_meadow"},
		2: {"name": "P2", "color": Color.CYAN, "area_id": "crystal_cavern"},
	}
	map.sync_friend_pins(players)

	var pin1: Dictionary = map.get_friend_pin(1)
	if pin1.is_empty() or String(pin1.get("node_id", "")) != "hub_meadow":
		print("FAIL: P1 should be pinned on the hub_meadow node, got=", pin1)
		ok = false

	var pin2: Dictionary = map.get_friend_pin(2)
	if pin2.is_empty() or String(pin2.get("node_id", "")) != "crystal_cavern":
		print("FAIL: P2 should be pinned on the crystal_cavern node, got=", pin2)
		ok = false
	elif not bool(pin2.get("in_stage", false)):
		print("FAIL: P2's pin should have in_stage == true")
		ok = false

	# --- Warp rules gate ---
	if map.request_warp_to_friend_on_map(1, 2, {"allow_warp_to_friend": false}) != false:
		print("FAIL: warp must be refused when allow_warp_to_friend is false")
		ok = false
	if map.request_warp_to_friend_on_map(1, 1, {"allow_warp_to_friend": true}) != false:
		print("FAIL: warp to self must return false")
		ok = false

	# --- Successful warp-to-friend ---
	map.place_player(1, "sunlit_plains") # P1 starts somewhere else on the map.
	var stub_net := _make_stub_network_manager()
	root.add_child(stub_net)

	var warp_events: Array[String] = []
	map.friend_warp_requested.connect(func(from_peer_id: int, target_peer_id: int, stage_id: String) -> void:
		warp_events.append(str(from_peer_id) + ":" + str(target_peer_id) + ":" + stage_id))

	if not map.request_warp_to_friend_on_map(1, 2, {"allow_warp_to_friend": true}, stub_net):
		print("FAIL: warp-to-friend with rules enabled should return true")
		ok = false
	if warp_events.size() != 1 or warp_events[0] != "1:2:crystal_cavern":
		print("FAIL: friend_warp_requested signal mismatch: ", warp_events)
		ok = false
	if String(map.player_nodes.get(1, "")) != "crystal_cavern":
		print("FAIL: P1's map node should move to P2's node, got=", map.player_nodes.get(1, ""))
		ok = false
	var calls: Array = stub_net.get("calls") as Array
	if calls.size() != 1 or String((calls[0] as Array)[0]) != "crystal_cavern" \
			or String((calls[0] as Array)[1]) != "default":
		print("FAIL: stub network manager warp mismatch: ", calls)
		ok = false

	root.remove_child(stub_net)
	stub_net.free()
	root.remove_child(map)
	map.free()
	return ok