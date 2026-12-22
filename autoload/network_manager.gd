extends Node

## ENet Network Manager & Party Rules (M02/M03)
## Host-authoritative lobby/area/coin state + configurable party rules +
## UDP LAN auto-discovery (--server dedicated flag support).

const DEFAULT_PORT: int = 42420
const DISCOVERY_PORT: int = 42421
const BROADCAST_INTERVAL: float = 1.0
const MAX_PLAYERS: int = 16
const STARTING_AREA: String = "hub_meadow"

const COLOR_PALETTE: Array[Color] = [
	Color("#e73b2f"), # Red
	Color("#f0803c"), # Orange
	Color("#f8d830"), # Yellow
	Color("#78c838"), # Green
	Color("#3cb868"), # Emerald
	Color("#40a0d8"), # Sky Blue
	Color("#4878d8"), # Blue
	Color("#8858c8"), # Purple
	Color("#d868a8"), # Pink
	Color("#a07850"), # Brown
	Color("#f8f8f8"), # White
	Color("#909090"), # Grey
	Color("#383838"), # Charcoal
	Color("#58e8d8"), # Turquoise
	Color("#c8f858"), # Lime
	Color("#f8a8c8")  # Rose
]

signal player_list_changed()
signal player_registered(peer_id: int, info: Dictionary)
signal player_unregistered(peer_id: int)
signal player_area_changed(peer_id: int, area_id: String, spawn_pos: Vector2)
signal party_rules_changed(rules: Dictionary)
signal player_coins_changed(peer_id: int, coins: int)
signal player_power_changed(peer_id: int, power_state: String, yoshi_color: String)
signal connection_succeeded()
signal connection_failed()
signal server_disconnected()
signal server_discovered(server_info: Dictionary) # {address, port, room_name, player_count, max_players, dedicated, last_seen_ms}
signal discovered_servers_changed(servers: Dictionary)

var players: Dictionary = {} # peer_id (int) -> {name: String, color: Color, area_id: String, coins: int, power_state: String}
var party_rules: Dictionary = {
	"player_head_bounce": true,
	"player_solid_collision": false,
	"player_grab_throw": true,
	"shared_pickups": false,
	"friendly_shell_hits": false,
	"allow_warp_to_friend": true,
	"coop_assist_respawn": true,
	"pvp_tag_mode": false
}

var local_player_name: String = "Player"
var room_name: String = "SMW LAN Party"
var is_dedicated_server: bool = false
var is_hosting: bool = false

# --- LAN discovery state (M03) ---
var discovered_servers: Dictionary = {}
var _udp_broadcaster: PacketPeerUDP = null
var _udp_listener: PacketPeerUDP = null
var _broadcast_timer: float = 0.0
var _host_port: int = DEFAULT_PORT
var _broadcast_discovery_port: int = DISCOVERY_PORT

# ------------------------------------------------------------------ helpers

func _area_registry() -> Node:
	# Works both as the AreaRegistry autoload AND when injected under root in headless tests.
	var node := get_node_or_null("/root/AreaRegistry")
	if node != null:
		return node
	return get_tree().root.get_node_or_null("AreaRegistry")

func _has_peer() -> bool:
	return multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED

func _connect_signal(sig: Signal, callable: Callable) -> void:
	if not sig.is_connected(callable):
		sig.connect(callable)

# ------------------------------------------------------------------ lifecycle

func host_game(player_name: String, port: int = DEFAULT_PORT, p_room_name: String = "SMW LAN Party", dedicated: bool = false) -> Error:
	local_player_name = player_name
	room_name = p_room_name
	is_dedicated_server = dedicated

	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	is_hosting = true
	_host_port = port

	_connect_signal(multiplayer.peer_connected, _on_peer_connected)
	_connect_signal(multiplayer.peer_disconnected, _on_peer_disconnected)
	_connect_signal(multiplayer.connected_to_server, _on_connected_to_server)
	_connect_signal(multiplayer.connection_failed, _on_connection_failed)
	_connect_signal(multiplayer.server_disconnected, _on_server_disconnected)

	if not dedicated:
		_register_player_local(1, player_name)
	return OK

func join_game(address: String, player_name: String, port: int = DEFAULT_PORT) -> Error:
	local_player_name = player_name
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(address, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	is_hosting = false

	_connect_signal(multiplayer.connected_to_server, _on_connected_to_server)
	_connect_signal(multiplayer.connection_failed, _on_connection_failed)
	_connect_signal(multiplayer.server_disconnected, _on_server_disconnected)
	return OK

func _process(delta: float) -> void:
	if _udp_broadcaster != null and is_hosting:
		_broadcast_timer += delta
		if _broadcast_timer >= BROADCAST_INTERVAL:
			_broadcast_timer = 0.0
			_send_discovery_packet()
	if _udp_listener != null:
		while _udp_listener.get_available_packet_count() > 0:
			var bytes: PackedByteArray = _udp_listener.get_packet()
			var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
			if typeof(parsed) != TYPE_DICTIONARY:
				continue
			var info: Dictionary = parsed
			if str(info.get("magic", "")) != "SMW_LAN_V1":
				continue
			var addr: String = _udp_listener.get_packet_ip()
			var src_port: int = _udp_listener.get_packet_port()
			var key: String = "%s:%d" % [addr, src_port]
			info["address"] = addr
			info["last_seen_ms"] = Time.get_ticks_msec()
			discovered_servers[key] = info
			server_discovered.emit(info)
			discovered_servers_changed.emit(discovered_servers)

func disconnect_game() -> void:
	stop_lan_broadcast()
	stop_lan_discovery()
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	players.clear()
	is_hosting = false
	is_dedicated_server = false
	player_list_changed.emit()

func _register_player_local(peer_id: int, player_name: String) -> void:
	players[peer_id] = {
		"name": player_name,
		"color": get_player_color(peer_id),
		"area_id": STARTING_AREA,
		"coins": 0,
		"power_state": "small",
		"yoshi_color": ""
	}
	player_registered.emit(peer_id, players[peer_id])
	player_list_changed.emit()

func _on_peer_connected(_id: int) -> void:
	pass

func _exit_tree() -> void:
	stop_lan_broadcast()
	stop_lan_discovery()

func _on_peer_disconnected(id: int) -> void:
	if _has_peer() and multiplayer.is_server():
		_rpc_player_left.rpc(id)
	elif players.has(id):
		players.erase(id)
		player_unregistered.emit(id)
		player_list_changed.emit()

func _on_connected_to_server() -> void:
	connection_succeeded.emit()
	_rpc_register_player.rpc_id(1, local_player_name)

func _on_connection_failed() -> void:
	connection_failed.emit()

func _on_server_disconnected() -> void:
	server_disconnected.emit()

# ------------------------------------------------------------------ queries

func get_player_color(peer_id: int) -> Color:
	return COLOR_PALETTE[absi(peer_id) % COLOR_PALETTE.size()]

func get_players_in_area(area_id: String) -> Array[int]:
	var ids: Array[int] = []
	for peer_id in players:
		var info: Dictionary = players[peer_id]
		if str(info["area_id"]) == area_id:
			ids.append(int(peer_id))
	return ids

# ------------------------------------------------------------------ party rules (server-authoritative)

func set_party_rule(key: String, value: bool) -> void:
	if not party_rules.has(key):
		return
	party_rules[key] = value
	if _has_peer() and multiplayer.is_server():
		_rpc_sync_party_rules.rpc(party_rules.duplicate(true))
	elif not _has_peer():
		party_rules_changed.emit(party_rules)

func set_party_rules(new_rules: Dictionary) -> void:
	for key in new_rules:
		if party_rules.has(key) and typeof(new_rules[key]) == TYPE_BOOL:
			party_rules[key] = new_rules[key]
	if _has_peer() and multiplayer.is_server():
		_rpc_sync_party_rules.rpc(party_rules.duplicate(true))
	elif not _has_peer():
		party_rules_changed.emit(party_rules)

@rpc("authority", "call_local", "reliable")
func _rpc_sync_party_rules(rules: Dictionary) -> void:
	for key in rules:
		if party_rules.has(key) and typeof(rules[key]) == TYPE_BOOL:
			party_rules[key] = rules[key]
	party_rules_changed.emit(party_rules)

# ------------------------------------------------------------------ warping

func request_area_warp(target_area_id: String, spawn_name: String = "default") -> void:
	if _has_peer() and not multiplayer.is_server():
		_rpc_request_warp.rpc_id(1, target_area_id, spawn_name)
		return
	var sender_id: int = 0
	if _has_peer():
		sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = multiplayer.get_unique_id() if _has_peer() else 1
	_handle_warp_request(sender_id, target_area_id, spawn_name)

func request_warp_to_friend(target_peer_id: int) -> void:
	if not bool(party_rules.get("allow_warp_to_friend", true)):
		return
	if not players.has(target_peer_id):
		return
	var info: Dictionary = players[target_peer_id]
	request_area_warp(str(info["area_id"]), "default")

@rpc("any_peer", "call_local", "reliable")
func _rpc_request_warp(target_area_id: String, spawn_name: String = "default") -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id == 0 and _has_peer():
		sender_id = multiplayer.get_unique_id()
	if sender_id == 0:
		sender_id = 1
	_handle_warp_request(sender_id, target_area_id, spawn_name)

func _handle_warp_request(sender_id: int, target_area_id: String, spawn_name: String) -> void:
	var registry := _area_registry()
	if registry == null or not registry.has_area(target_area_id):
		return
	if not players.has(sender_id):
		return
	var spawn_pos: Vector2 = registry.get_world_spawn(target_area_id, spawn_name)
	players[sender_id]["area_id"] = target_area_id
	_rpc_apply_warp.rpc(sender_id, target_area_id, spawn_pos)

@rpc("authority", "call_local", "reliable")
func _rpc_apply_warp(peer_id: int, area_id: String, spawn_pos: Vector2) -> void:
	if players.has(peer_id):
		players[peer_id]["area_id"] = area_id
	player_area_changed.emit(peer_id, area_id, spawn_pos)

# ------------------------------------------------------------------ registration / coins / sync

@rpc("any_peer", "call_local", "reliable")
func _rpc_register_player(player_name: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id == 0 and _has_peer():
		sender_id = multiplayer.get_unique_id()
	if sender_id == 0 or players.has(sender_id):
		return
	_register_player_local(sender_id, player_name)
	_rpc_sync_full_state.rpc(players.duplicate(true))
	_rpc_sync_party_rules.rpc_id(sender_id, party_rules.duplicate(true))

func add_coin_for_player(peer_id: int, amount: int = 1) -> void:
	if not players.has(peer_id):
		return
	var info: Dictionary = players[peer_id]
	info["coins"] = int(info["coins"]) + amount
	if _has_peer() and multiplayer.is_server():
		_rpc_sync_coins.rpc(peer_id, int(info["coins"]))
	elif not _has_peer():
		player_coins_changed.emit(peer_id, int(info["coins"]))

@rpc("authority", "call_local", "reliable")
func _rpc_sync_coins(peer_id: int, coins: int) -> void:
	if players.has(peer_id):
		players[peer_id]["coins"] = coins
	player_coins_changed.emit(peer_id, coins)

@rpc("authority", "call_local", "reliable")
func _rpc_sync_full_state(state: Dictionary) -> void:
	players.clear()
	for peer_id in state:
		var info: Dictionary = state[peer_id]
		info["name"] = str(info.get("name", "Player"))
		info["color"] = info.get("color", get_player_color(int(peer_id)))
		info["area_id"] = str(info.get("area_id", STARTING_AREA))
		info["coins"] = int(info.get("coins", 0))
		info["power_state"] = str(info.get("power_state", "small"))
		info["yoshi_color"] = str(info.get("yoshi_color", ""))
		players[int(peer_id)] = info
	player_list_changed.emit()

# ------------------------------------------------------------------ power-up & mount sync (M26)

## Requests a power-state / Yoshi-color loadout update. Clients relay to the
## server; the host (or an offline single player) is handled directly.
func update_player_loadout(new_power_state: String, new_yoshi_color: String = "") -> void:
	if _has_peer() and not multiplayer.is_server():
		_rpc_request_loadout_update.rpc_id(1, new_power_state, new_yoshi_color)
		return
	var sender_id: int = 0
	if _has_peer():
		sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0 or not players.has(sender_id):
		sender_id = multiplayer.get_unique_id() if _has_peer() else 1
	_handle_loadout_update(sender_id, new_power_state, new_yoshi_color)

@rpc("any_peer", "call_local", "reliable")
func _rpc_request_loadout_update(power_state: String, yoshi_color: String) -> void:
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id == 0 and _has_peer():
		sender_id = multiplayer.get_unique_id()
	if sender_id == 0 or not players.has(sender_id):
		return
	_handle_loadout_update(sender_id, power_state, yoshi_color)

## Server-side authority: validates the requested loadout, stores it on the
## sender's entry, and broadcasts the authoritative result to all peers.
func _handle_loadout_update(peer_id: int, power_state: String, yoshi_color: String) -> void:
	if not multiplayer.is_server():
		return
	var valid_power_states: Array[String] = ["small", "super", "fire", "cape"]
	var valid_yoshi_colors: Array[String] = ["", "green", "red", "blue", "yellow"]
	if not valid_power_states.has(power_state):
		return
	if not valid_yoshi_colors.has(yoshi_color):
		return
	if not players.has(peer_id):
		return
	players[peer_id]["power_state"] = power_state
	players[peer_id]["yoshi_color"] = yoshi_color
	if _has_peer():
		_rpc_apply_loadout.rpc(peer_id, power_state, yoshi_color)
	else:
		_apply_loadout(peer_id, power_state, yoshi_color)

@rpc("authority", "call_local", "reliable")
func _rpc_apply_loadout(peer_id: int, power_state: String, yoshi_color: String) -> void:
	_apply_loadout(peer_id, power_state, yoshi_color)

func _apply_loadout(peer_id: int, power_state: String, yoshi_color: String) -> void:
	if players.has(peer_id):
		players[peer_id]["power_state"] = power_state
		players[peer_id]["yoshi_color"] = yoshi_color
	player_power_changed.emit(peer_id, power_state, yoshi_color)

@rpc("authority", "call_local", "reliable")
func _rpc_player_left(peer_id: int) -> void:
	if players.has(peer_id):
		players.erase(peer_id)
		player_unregistered.emit(peer_id)
		player_list_changed.emit()

# ------------------------------------------------------------------ UDP LAN discovery (M03)

func start_lan_broadcast(port: int = DEFAULT_PORT, discovery_port: int = DISCOVERY_PORT) -> void:
	_host_port = port
	_broadcast_discovery_port = discovery_port
	_broadcast_timer = 0.0
	if _udp_broadcaster == null:
		_udp_broadcaster = PacketPeerUDP.new()
		_udp_broadcaster.set_broadcast_enabled(true)
	_send_discovery_packet()

func stop_lan_broadcast() -> void:
	if _udp_broadcaster != null:
		_udp_broadcaster.close()
		_udp_broadcaster = null

func start_lan_discovery(discovery_port: int = DISCOVERY_PORT) -> Error:
	stop_lan_discovery()
	var listener := PacketPeerUDP.new()
	var err: Error = listener.bind(discovery_port)
	if err != OK:
		listener.close()
		return err
	_udp_listener = listener
	return OK

func stop_lan_discovery() -> void:
	if _udp_listener != null:
		_udp_listener.close()
		_udp_listener = null

func parse_cli_server_args(args: PackedStringArray) -> Dictionary:
	var result: Dictionary = {"is_server": false, "port": DEFAULT_PORT, "room_name": room_name}
	for i in range(args.size()):
		var arg: String = args[i]
		if arg == "--server":
			result["is_server"] = true
		elif arg.begins_with("--port="):
			var port_text: String = arg.trim_prefix("--port=")
			if port_text.is_valid_int():
				result["port"] = maxi(1, int(port_text))
		elif arg == "--port" and i + 1 < args.size():
			if args[i + 1].is_valid_int():
				result["port"] = maxi(1, int(args[i + 1]))
		elif arg.begins_with("--room="):
			var name_part: String = arg.trim_prefix("--room=")
			if not name_part.is_empty():
				result["room_name"] = name_part
	return result

func _send_discovery_packet() -> void:
	if _udp_broadcaster == null:
		return
	var payload: Dictionary = {
		"magic": "SMW_LAN_V1",
		"room_name": room_name,
		"port": _host_port,
		"player_count": players.size(),
		"max_players": MAX_PLAYERS,
		"dedicated": is_dedicated_server
	}
	var data: PackedByteArray = JSON.stringify(payload).to_utf8_buffer()
	_udp_broadcaster.set_dest_address("255.255.255.255", _broadcast_discovery_port)
	_udp_broadcaster.put_packet(data)
	_udp_broadcaster.set_dest_address("127.0.0.1", _broadcast_discovery_port)
	_udp_broadcaster.put_packet(data)