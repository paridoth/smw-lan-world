extends SceneTree

const DISCOVERY_TEST_PORT: int = 42435
const DISCOVERY_LISTEN_PORT: int = 42436

var _frames: int = 0
var _elapsed: float = 0.0
var _ok: bool = true
var _net: Node = null
var _area_registry: Node = null
var _discovery_hits: Array = []

func _initialize() -> void:
	pass

var _started: bool = false

func _process(delta: float) -> bool:
	if not _started:
		_run_tests()
		_started = true
		return false
	# Wait for discovery packets (broadcasts go out immediately, then every 1.0s).
	_elapsed += delta
	if not _discovery_hits.is_empty():
		_finish()
		return true
	if _elapsed > 3.0:
		print("FAIL: M03 timed out waiting for server_discovered")
		_ok = false
		_finish()
		return true
	return false

func _run_tests() -> void:
	_area_registry = root.get_node_or_null("AreaRegistry")
	if _area_registry == null:
		_area_registry = load("res://autoload/area_registry.gd").new()
		_area_registry.name = "AreaRegistry"
		root.add_child(_area_registry)

	_net = root.get_node_or_null("NetworkManager")
	if _net == null:
		_net = load("res://autoload/network_manager.gd").new()
		_net.name = "NetworkManager"
		root.add_child(_net)

	# --- CLI arg parsing ---
	var cli_args := PackedStringArray(["--server", "--port=42444", "--room=NightLAN"])
	var parsed: Dictionary = _net.parse_cli_server_args(cli_args)
	if bool(parsed.get("is_server", false)) != true:
		print("FAIL: parse_cli_server_args did not detect --server")
		_ok = false
	if int(parsed.get("port", 0)) != 42444:
		print("FAIL: parse_cli_server_args port mismatch: ", parsed.get("port"))
		_ok = false
	if str(parsed.get("room_name", "")) != "NightLAN":
		print("FAIL: parse_cli_server_args room_name mismatch: ", parsed.get("room_name"))
		_ok = false

	# --- dedicated host with empty player list ---
	var err: Error = _net.host_game("Server", DISCOVERY_TEST_PORT, "DiscoveryTest", true)
	if err != OK:
		print("FAIL: host_game returned error ", err)
		_ok = false
	if not bool(_net.is_dedicated_server):
		print("FAIL: is_dedicated_server not set")
		_ok = false
	if not _net.players.is_empty():
		print("FAIL: dedicated server should have empty players dict")
		_ok = false

	# --- start discovery listener + host broadcaster ---
	var listen_err: Error = _net.start_lan_discovery(DISCOVERY_LISTEN_PORT)
	if listen_err != OK:
		print("FAIL: start_lan_discovery returned error ", listen_err)
		_ok = false
	_net.server_discovered.connect(_on_server_discovered)
	_net.start_lan_broadcast(DISCOVERY_TEST_PORT, DISCOVERY_LISTEN_PORT)

func _on_server_discovered(info: Dictionary) -> void:
	if str(info.get("room_name", "")) == "DiscoveryTest" \
			and int(info.get("port", 0)) == DISCOVERY_TEST_PORT \
			and bool(info.get("dedicated", false)):
		_discovery_hits.append(info)

func _finish() -> void:
	if _net != null:
		_net.disconnect_game()
	if _net != null and is_instance_valid(_net):
		root.remove_child(_net)
		_net.free()
	if _area_registry != null and is_instance_valid(_area_registry):
		root.remove_child(_area_registry)
		_area_registry.free()
	if _ok:
		print("PASS: M03")
	else:
		print("FAIL: M03 assertions failed")
	quit(0 if _ok else 1)