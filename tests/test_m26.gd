extends SceneTree

## M26 headless LAN test: real 2-process ENet session on port 42451.
## Joins a dedicated server, requests a cape/blue loadout via
## NetworkManager.update_player_loadout(), verifies the player_power_changed
## signal + players entry, then exercises Player._rpc_sync_loadout() on a
## remote Player instance (fire/starman/red Yoshi tint, tall hitbox).

const SERVER_PORT: int = 42451
const START_DELAY_MS: int = 800
const OVERALL_TIMEOUT_MS: int = 12000

var _ran: bool = false # terminal guard (AGENTS.md headless-hang rule)
var _finished: bool = false
var _start_ms: int = -1
var _server_pid: int = -1
var _signals_connected: bool = false
var _join_attempted: bool = false
var _connected: bool = false
var _loadout_requested: bool = false
var _power_verified: bool = false
var _sync_loadout_tested: bool = false

# ------------------------------------------------------------------ lifecycle

func _initialize() -> void:
	_server_pid = OS.create_process(OS.get_executable_path(), [
		"--headless",
		"--path", ProjectSettings.globalize_path("res://"),
		"--",
		"--server",
		"--port=42451",
		"--room=LoadoutLAN"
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
	net.connect("player_power_changed", Callable(self, "_on_player_power_changed"))

# ------------------------------------------------------------------ frame runner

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
		var err: Error = net.join_game("127.0.0.1", "LoadoutClient", SERVER_PORT)
		if err != OK:
			_finish(false, "join_game returned error %d" % err)
			return true
		return false

	if not _connected or now_ms - _start_ms > OVERALL_TIMEOUT_MS:
		if not _connected and now_ms - _start_ms > OVERALL_TIMEOUT_MS:
			_finish(false, "timed out waiting for connection + player registration")
		return false

	var local_id: int = net.multiplayer.get_unique_id()
	if not _loadout_requested:
		if not net.players.has(local_id):
			if now_ms - _start_ms > OVERALL_TIMEOUT_MS:
				_finish(false, "timed out waiting for player registration")
			return false # wait for full-state sync
		if str(net.players[local_id].get("power_state", "")) != "small" \
				or str(net.players[local_id].get("yoshi_color", "#missing")) != "":
			_finish(false, "registered entry lacks power_state/yoshi_color defaults")
			return true
		_loadout_requested = true
		net.update_player_loadout("cape", "blue")
		return false # wait for player_power_changed

	if _power_verified and not _sync_loadout_tested:
		_sync_loadout_tested = true
		var player_script := load("res://scripts/player/player.gd") as GDScript
		if player_script == null:
			_finish(false, "failed to load player.gd")
			return true
		var remote_player: CharacterBody2D = player_script.new() as CharacterBody2D
		root.add_child(remote_player)
		remote_player._rpc_sync_loadout("fire", true, false, "red")
		if str(remote_player.get("power_state")) != "fire" \
				or bool(remote_player.get("is_starman")) != true \
				or str(remote_player.get("remote_yoshi_color")) != "red":
			_finish(false, "_rpc_sync_loadout did not apply fire/starman/red loadout")
			return true
		var shape := remote_player.get_node_or_null("CollisionShape2D") as CollisionShape2D
		var rect := shape.shape as RectangleShape2D if shape != null else null
		if rect == null or absf(rect.size.y - 26.0) > 0.001:
			_finish(false, "expected hitbox height 26.0 after fire upgrade, got %s" \
				% [str(rect.size if rect != null else Vector2.ZERO)])
			return true
		root.remove_child(remote_player)
		remote_player.free()
		if _power_verified:
			_finish(true, "")
		return false

	if now_ms - _start_ms > OVERALL_TIMEOUT_MS and not _power_verified:
		_finish(false, "timed out waiting for player_power_changed(cape/blue)")
	return false

# ------------------------------------------------------------------ signal handlers

func _on_connection_succeeded() -> void:
	_connected = true

func _on_player_power_changed(peer_id: int, power_state: String, yoshi_color: String) -> void:
	if not _loadout_requested or _power_verified:
		return
	var net := root.get_node_or_null("NetworkManager")
	if net == null:
		return
	var local_id: int = net.multiplayer.get_unique_id()
	if peer_id != local_id or power_state != "cape" or yoshi_color != "blue":
		return
	if not net.players.has(local_id) \
			or str(net.players[local_id].get("power_state", "")) != "cape" \
			or str(net.players[local_id].get("yoshi_color", "")) != "blue":
		_finish(false, "players[%d] entry does not reflect cape/blue loadout" % local_id)
		return
	_power_verified = true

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
		print("PASS: M26")
		quit(0)
	else:
		print("FAIL: M26 — ", reason)
		quit(1)