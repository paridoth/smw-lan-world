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
	var ok: bool = _test_area_manager()
	if ok:
		print("PASS: M51")
		quit(0)
	else:
		quit(1)

func _make_manager(server_mode: bool) -> Node:
	var registry = load("res://autoload/area_registry.gd").new()
	root.add_child(registry)
	var manager = load("res://scripts/world/area_manager.gd").new()
	manager.setup(root, registry, server_mode)
	root.add_child(manager)
	return manager

func _test_area_manager() -> bool:
	var ok: bool = true

	# --- Server mode: only occupied areas are loaded ---
	var server_mgr = _make_manager(true)
	var players: Dictionary = {
		1: {"area_id": "hub_meadow"},
		2: {"area_id": "crystal_cavern"}
	}
	server_mgr.sync_for_players(players)
	if server_mgr.loaded_areas.size() != 2 or not server_mgr.loaded_areas.has("hub_meadow") or not server_mgr.loaded_areas.has("crystal_cavern"):
		print("FAIL: server should load exactly hub_meadow + crystal_cavern, loaded=", server_mgr.loaded_areas.keys())
		ok = false
	if server_mgr.loaded_areas.has("sunlit_plains") or server_mgr.loaded_areas.has("sky_bridges"):
		print("FAIL: server must NOT pre-load unoccupied areas (sunlit_plains/sky_bridges)")
		ok = false

	# --- Server grace period: empty area stays loaded briefly, then unloads ---
	var unloaded_events: Array[String] = []
	server_mgr.area_unloaded.connect(func(aid: String) -> void: unloaded_events.append(aid))

	players[2]["area_id"] = "hub_meadow"
	server_mgr.sync_for_players(players)
	if not server_mgr.loaded_areas.has("crystal_cavern"):
		print("FAIL: crystal_cavern should stay loaded during grace period")
		ok = false
	_step_manager(server_mgr, 10.0)
	if unloaded_events.has("crystal_cavern"):
		print("FAIL: crystal_cavern must survive 10s of a 30s grace period")
		ok = false
	_step_manager(server_mgr, 21.0) # total 31s stepped > 30s grace
	if server_mgr.loaded_areas.has("crystal_cavern"):
		print("FAIL: crystal_cavern should unload after grace expires")
		ok = false
	if not unloaded_events.has("crystal_cavern"):
		print("FAIL: area_unloaded('crystal_cavern') was never emitted, events=", unloaded_events)
		ok = false

	# --- Client mode: only the local player's area is loaded ---
	var client_mgr = _make_manager(false)
	client_mgr.is_server_mode = false
	var client_players: Dictionary = {
		1: {"area_id": "hub_meadow"},
		2: {"area_id": "crystal_cavern"}
	}
	client_mgr.sync_for_players(client_players, 1)
	if client_mgr.loaded_areas.size() != 1 or not client_mgr.loaded_areas.has("hub_meadow"):
		print("FAIL: client should load ONLY hub_meadow for local P1, loaded=", client_mgr.loaded_areas.keys())
		ok = false

	client_players[1]["area_id"] = "sunlit_plains"
	client_mgr.sync_for_players(client_players, 1)
	if not client_mgr.loaded_areas.has("sunlit_plains"):
		print("FAIL: client should load sunlit_plains after local warp")
		ok = false
	if client_mgr.loaded_areas.has("hub_meadow"):
		print("FAIL: client must immediately unload hub_meadow on warp")
		ok = false

	# --- Interest filtering ---
	var filter_players: Dictionary = {
		1: {"area_id": "hub_meadow"},
		2: {"area_id": "crystal_cavern"},
		3: {"area_id": "hub_meadow"}
	}
	var interested = server_mgr.get_interested_peers("hub_meadow", filter_players)
	interested.sort()
	if interested != [1, 3]:
		print("FAIL: get_interested_peers should be [1, 3], got ", interested)
		ok = false

	# --- unload_area returns bool ---
	if server_mgr.unload_area("hub_meadow") != true or server_mgr.loaded_areas.has("hub_meadow"):
		print("FAIL: unload_area('hub_meadow') should return true and free the node")
		ok = false
	if server_mgr.unload_area("hub_meadow") != false:
		print("FAIL: unloading an already-unloaded area should return false")
		ok = false

	return ok

func _step_manager(manager, duration: float) -> void:
	var steps: int = int(roundf(duration / 0.05))
	for i in range(steps):
		manager.step_streaming(0.05)