extends SceneTree

## M10 headless LAN smoke test: real 2-process ENet session.
## Spawns a dedicated server child process on port 42449, joins it from this
## process, verifies player registration in hub_meadow, then warps to
## crystal_cavern and validates the exact spawn position. Always kills the
## child server before quitting.

const SERVER_PORT: int = 42449
const START_DELAY_MS: int = 800
const OVERALL_TIMEOUT_MS: int = 10000

var _ran: bool = false # terminal guard (AGENTS.md headless-hang rule)
var _finished: bool = false
var _start_ms: int = -1
var _server_pid: int = -1
var _signals_connected: bool = false
var _join_attempted: bool = false
var _connected: bool = false
var _warp_requested: bool = false
var _warp_verified: bool = false
func _net_player_count() -> int:
	var net := root.get_node_or_null("NetworkManager")
	if net == null:
		return -1
	return int(net.get("players").size())

# ------------------------------------------------------------------ lifecycle

func _initialize() -> void:
	_server_pid = OS.create_process(OS.get_executable_path(), [
		"--headless",
		"--path", ProjectSettings.globalize_path("res://"),
		"--",
		"--server",
		"--port=42449",
		"--room=SmokeLAN"
	])
	_start_ms = Time.get_ticks_msec()

func _ensure_signal_connections() -> void:
	if _signals_connected:
		return
	var net := root.get_node_or_null("NetworkManager")
	if net == null:
		return
	_signals_connected = true
	net.connect("connection_succeeded", Callable(self, "_on_connection_succeeded"))
	net.connect("player_area_changed", Callable(self, "_on_player_area_changed"))

func _process(_delta: float) -> bool:
	if _ran:
		return true
	var now_ms: int = Time.get_ticks_msec()
	if _server_pid <= 0:
		_finish(false, "failed to spawn dedicated server child process")
		return true
	_ensure_signal_connections()
	if now_ms - _start_ms < START_DELAY_MS:
		return false # give the dedicated server time to bind its port

	var net := root.get_node_or_null("NetworkManager")
	if net == null:
		_finish(false, "NetworkManager autoload missing")
		return true

	if not _join_attempted:
		_join_attempted = true
		var err: Error = net.join_game("127.0.0.1", "SmokeClient", SERVER_PORT)
		if err != OK:
			_finish(false, "join_game returned error %d" % err)
			return true
		return false

	if not _connected:
		if now_ms - _start_ms > OVERALL_TIMEOUT_MS:
			_finish(false, "timed out waiting for connection + player registration")
		return false

	# Registration check: the local peer must exist in hub_meadow.
	var local_id: int = net.multiplayer.get_unique_id()
	if not _warp_requested:
		if not net.players.has(local_id):
			if now_ms - _start_ms > OVERALL_TIMEOUT_MS:
				_finish(false, "timed out waiting for player registration")
			return false # wait for full-state sync
		var info: Dictionary = net.players[local_id]
		if str(info.get("area_id", "")) != "hub_meadow":
			_finish(false, "local peer expected in hub_meadow, got '" + str(info.get("area_id", "")) + "'")
			return true
		_warp_requested = true
		net.request_area_warp("crystal_cavern", "from_hub")
		return false # wait for player_area_changed

	if not _warp_verified and now_ms - _start_ms > OVERALL_TIMEOUT_MS:
		_finish(false, "timed out waiting for warp to crystal_cavern")
	if _warp_verified:
		_finish(true, "")
	return false

# ------------------------------------------------------------------ signal handlers

func _on_connection_succeeded() -> void:
	_connected = true

func _on_player_area_changed(peer_id: int, area_id: String, spawn_pos: Vector2) -> void:
	if not _warp_requested or _warp_verified:
		return
	var net := root.get_node_or_null("NetworkManager")
	var registry := root.get_node_or_null("AreaRegistry")
	if net == null or registry == null:
		return
	if peer_id != net.multiplayer.get_unique_id() or area_id != "crystal_cavern":
		return
	var expected_spawn: Vector2 = registry.get_world_spawn("crystal_cavern", "from_hub")
	if spawn_pos != expected_spawn:
		_finish(false, "warp spawn mismatch: got %s, expected %s" % [str(spawn_pos), str(expected_spawn)])
		return
	_warp_verified = true

# ------------------------------------------------------------------ finish

func _finish(ok: bool, reason: String) -> void:
	if _finished:
		return
	_finished = true
	_ran = true
	if _server_pid > 0:
		var killed: int = OS.kill(_server_pid)
		print("child server pid %d kill result %d" % [_server_pid, killed])
	print("TEST: finish ok=", ok, " reason=", reason)
	if ok:
		print("PASS: M10")
		quit(0)
	else:
		print("FAIL: M10 — ", reason)
		quit(1)