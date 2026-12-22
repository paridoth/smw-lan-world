extends Node2D

## M10 — Root game orchestrator: builds world & UI from code, wires every
## NetworkManager signal to player-node sync, and supports --server
## dedicated LAN hosting straight from the command line.

const PLAYER_SCRIPT_PATH := "res://scripts/player/player.gd"
const LOBBY_UI_SCRIPT_PATH := "res://scripts/ui/lobby_ui.gd"
const GAME_HUD_SCRIPT_PATH := "res://scripts/ui/game_hud.gd"

var world_root: Node2D = null
var players_root: Node2D = null
var lobby_ui: CanvasLayer = null
var game_hud: CanvasLayer = null

var _net: Node = null        # NetworkManager autoload
var _registry: Node = null   # AreaRegistry autoload
var _world_built: bool = false

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	_net = get_node_or_null("/root/NetworkManager")
	_registry = get_node_or_null("/root/AreaRegistry")

	world_root = Node2D.new()
	world_root.name = "WorldRoot"
	add_child(world_root)

	players_root = Node2D.new()
	players_root.name = "PlayersRoot"
	add_child(players_root)

	lobby_ui = (load(LOBBY_UI_SCRIPT_PATH) as GDScript).new()
	lobby_ui.host_requested.connect(_on_host_requested)
	lobby_ui.join_requested.connect(_on_join_requested)
	add_child(lobby_ui)

	game_hud = (load(GAME_HUD_SCRIPT_PATH) as GDScript).new()
	game_hud.warp_to_friend_requested.connect(_on_warp_to_friend_requested)
	add_child(game_hud)

	_connect_network_signals()

	var cli_args := OS.get_cmdline_user_args() + OS.get_cmdline_args()
	var options: Dictionary = _net.parse_cli_server_args(cli_args)
	if bool(options.get("is_server", false)):
		var port: int = int(options.get("port", 42420))
		lobby_ui.hide()
		game_hud.hide()
		_net.host_game("Dedicated", port, str(options.get("room_name", "SMW LAN Party")), true)
		_net.start_lan_broadcast(port)
		_build_world()
		print("DEDICATED_SERVER_READY port=" + str(port))
	else:
		lobby_ui.show()
		game_hud.hide()
		_net.start_lan_discovery()

func _connect_network_signals() -> void:
	_net.player_list_changed.connect(_on_player_list_changed)
	_net.player_registered.connect(_on_player_registered)
	_net.player_unregistered.connect(_on_player_unregistered)
	_net.player_area_changed.connect(_on_player_area_changed)
	_net.party_rules_changed.connect(_on_party_rules_changed)
	_net.player_coins_changed.connect(_on_player_coins_changed)
	_net.discovered_servers_changed.connect(_on_discovered_servers_changed)
	_net.connection_succeeded.connect(_on_connection_succeeded)
	_net.connection_failed.connect(_on_connection_failed)
	_net.server_disconnected.connect(_on_server_disconnected)

# ------------------------------------------------------------------ world building

## Idempotently builds every registered area plus its warps, blocks, coins, and enemies.
func _build_world() -> void:
	if _world_built or world_root == null or _registry == null:
		return
	_world_built = true
	var builder: GDScript = load("res://scripts/world/area_builder.gd") as GDScript
	var areas: Dictionary = builder.call("build_all_areas", world_root, _registry)
	var warp_script: GDScript = load("res://scripts/world/warp_portal.gd") as GDScript
	var question_script: GDScript = load("res://scripts/world/question_block.gd") as GDScript
	var brick_script: GDScript = load("res://scripts/world/brick_block.gd") as GDScript
	var coin_script: GDScript = load("res://scripts/world/coin_pickup.gd") as GDScript
	var enemy_script: GDScript = load("res://scripts/world/test_enemy.gd") as GDScript
	for area_id in areas:
		var area_node := areas[area_id] as Node2D
		warp_script.call("spawn_warps_for_area", area_node)
		question_script.call("spawn_for_area", area_node)
		brick_script.call("spawn_for_area", area_node)
		coin_script.call("spawn_for_area", area_node)
		enemy_script.call("spawn_for_area", area_node)

# ------------------------------------------------------------------ player node sync

func _local_peer_id() -> int:
	if _net == null or _net.multiplayer == null:
		return 0
	var peer := _net.multiplayer.multiplayer_peer
	if peer != null and peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		return _net.multiplayer.get_unique_id()
	return 1 if bool(_net.is_hosting) else 0

func _get_local_player() -> Node2D:
	if players_root == null:
		return null
	for child in players_root.get_children():
		var player := child as Node2D
		if player != null and bool(player.get("is_local_player")) and int(player.get("peer_id")) == _local_peer_id():
			return player
	return null

func _get_all_player_nodes() -> Array:
	var nodes: Array = []
	if players_root == null:
		return nodes
	for child in players_root.get_children():
		nodes.append(child)
	return nodes

## Spawns/updates one Player node per connected peer and refreshes the HUD roster.
func _sync_player_nodes() -> void:
	if _net == null or players_root == null:
		return
	var local_id: int = _local_peer_id()
	for peer_id in _net.players.keys():
		var pid: int = int(peer_id)
		var node_path := "Player_%d" % pid
		var player_node := players_root.get_node_or_null(NodePath(node_path)) as Node2D
		if player_node == null:
			var player_script: GDScript = load(PLAYER_SCRIPT_PATH) as GDScript
			player_node = player_script.new() as Node2D
			if player_node == null:
				continue
			player_node.name = node_path
			players_root.add_child(player_node)
		var info: Dictionary = _net.players[pid]
		var area_id: String = str(info.get("area_id", "hub_meadow"))
		player_node.call("configure", pid, str(info.get("name", "Player")), info.get("color", Color.WHITE), pid == local_id, area_id)
		player_node.call("set_multiplayer_authority", pid)
		player_node.call("apply_party_rules", _net.party_rules)
		if not player_node.has_meta("positioned"):
			player_node.call("teleport_to_area", area_id, _registry.get_world_spawn(area_id, "default"), _registry.get_world_bounds(area_id))
			player_node.set_meta("positioned", true)
	# Remove nodes for peers that disconnected.
	for child in players_root.get_children():
		var node_name := str(child.name)
		if node_name.begins_with("Player_"):
			var pid_text := node_name.trim_prefix("Player_")
			if not _net.players.has(int(pid_text)):
				players_root.remove_child(child)
				child.queue_free()
	_refresh_roster()

func _refresh_roster() -> void:
	if game_hud == null or _net == null:
		return
	game_hud.call("update_roster", _net.players, _local_peer_id(), bool(_net.party_rules.get("allow_warp_to_friend", true)), _registry)

# ------------------------------------------------------------------ per-frame

func _physics_process(delta: float) -> void:
	var local_player := _get_local_player()
	if local_player == null or _net == null:
		return
	local_player.call("check_head_bounce", _get_all_player_nodes(), _net.party_rules)
	# M18: co-op bubble rescue floats the bubbled player toward a teammate.
	if bool(local_player.get("is_in_bubble")):
		local_player.call("step_bubble", delta, _get_all_player_nodes())
	_update_hud_for_local(local_player)

func _update_hud_for_local(player_node: Node2D) -> void:
	if game_hud == null or _net == null:
		return
	var area_id: String = str(player_node.get("current_area_id"))
	var display_name := area_id
	if _registry != null and _registry.has_area(area_id):
		display_name = str(_registry.get_area(area_id).get("display_name", area_id))
	var coins := 0
	var info: Dictionary = _net.players.get(int(player_node.get("peer_id")), {})
	if not info.is_empty():
		coins = int(info.get("coins", 0))
	var p_meter_percent := clampf(float(player_node.get("p_meter")) * 100.0, 0.0, 100.0)
	game_hud.call("update_local_stats", display_name, coins, p_meter_percent)

# ------------------------------------------------------------------ signal handlers

func _on_player_list_changed() -> void:
	_sync_player_nodes()

func _on_player_registered(peer_id: int, _info: Dictionary) -> void:
	_sync_player_nodes()

func _on_player_unregistered(peer_id: int) -> void:
	var node_path := NodePath("Player_%d" % peer_id)
	if players_root != null and players_root.has_node(node_path):
		var node := players_root.get_node(node_path)
		players_root.remove_child(node)
		node.queue_free()
	_refresh_roster()

func _on_player_area_changed(peer_id: int, area_id: String, spawn_pos: Vector2) -> void:
	if players_root == null or _registry == null:
		return
	var node_path := "Player_%d" % peer_id
	var player_node := players_root.get_node_or_null(NodePath(node_path)) as Node2D
	if player_node != null:
		player_node.call("teleport_to_area", area_id, spawn_pos, _registry.get_world_bounds(area_id))
	if peer_id == _local_peer_id():
		_update_hud_for_local(player_node)

func _on_party_rules_changed(rules: Dictionary) -> void:
	if players_root == null:
		return
	for child in players_root.get_children():
		var player := child as Node2D
		if player != null:
			player.call("apply_party_rules", rules)

func _on_player_coins_changed(_peer_id: int, _coins: int) -> void:
	var local_player := _get_local_player()
	if local_player != null:
		_update_hud_for_local(local_player)

func _on_discovered_servers_changed(servers: Dictionary) -> void:
	if lobby_ui != null:
		lobby_ui.call("update_discovered_servers", servers)

func _on_connection_succeeded() -> void:
	_build_world()
	_sync_player_nodes()
	if lobby_ui != null:
		lobby_ui.hide()
	if game_hud != null:
		game_hud.show()

func _on_connection_failed() -> void:
	if lobby_ui != null:
		lobby_ui.call("set_status", "Connection failed. Try again.")
		lobby_ui.show()
	if game_hud != null:
		game_hud.hide()

func _on_server_disconnected() -> void:
	if lobby_ui != null:
		lobby_ui.call("set_status", "Server disconnected.")
		lobby_ui.show()
	if game_hud != null:
		game_hud.hide()

# ------------------------------------------------------------------ lobby actions

func _on_host_requested(player_name: String, room_name: String, port: int, rules: Dictionary) -> void:
	var err: Error = _net.host_game(player_name, port, room_name, false)
	if err != OK:
		lobby_ui.call("set_status", "Host failed (port %d in use?)." % port)
		return
	_net.set_party_rules(rules)
	_net.start_lan_broadcast(port)
	_build_world()
	_sync_player_nodes()
	lobby_ui.hide()
	game_hud.show()

func _on_join_requested(address: String, player_name: String, port: int) -> void:
	lobby_ui.call("set_status", "Connecting to %s:%d ..." % [address, port])
	var err: Error = _net.join_game(address, player_name, port)
	if err != OK:
		lobby_ui.call("set_status", "Join failed (ENet error %d)." % err)

func _on_warp_to_friend_requested(target_peer_id: int) -> void:
	_net.request_warp_to_friend(target_peer_id)