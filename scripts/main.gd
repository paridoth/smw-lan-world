extends Node2D

## M10 — Root game orchestrator: builds world & UI from code, wires every
## NetworkManager signal to player-node sync, and supports --server
## dedicated LAN hosting straight from the command line.

const PLAYER_SCRIPT_PATH := "res://scripts/player/player.gd"
const LOBBY_UI_SCRIPT_PATH := "res://scripts/ui/lobby_ui.gd"
const GAME_HUD_SCRIPT_PATH := "res://scripts/ui/game_hud.gd"

# Playable Integration Pass — data-driven stage pipeline scripts. Preloaded by
# path (headless-safe: never rely on the global-class cache). Static helpers
# are called directly through these constants.
const StageLoaderScript := preload("res://scripts/world/stage_loader.gd")
const CampaignManifestScript := preload("res://scripts/campaign/campaign_manifest.gd")
const ParallaxBgBuilderScript := preload("res://scripts/art/parallax_bg_builder.gd")
const DisplayScalerScript := preload("res://scripts/art/display_scaler.gd")
# AI Frontier host node script (instantiated at runtime).
const AiFrontierManagerScript := preload("res://scripts/gen/ai_frontier_manager.gd")

## StageData biome -> AudioManager theme id.
const BIOME_MUSIC: Dictionary = {
	"meadow": "meadow", "plains": "forest", "cavern": "cave", "sky": "sky",
	"water": "water", "ghost": "ghost", "castle": "castle", "star": "star",
	"special": "special",
}

var world_root: Node2D = null
var players_root: Node2D = null
var stage_root: Node2D = null
var lobby_ui: CanvasLayer = null
var game_hud: CanvasLayer = null

# Playable Integration Pass state.
var _frontier_manager: Node = null
var _pause_overlay: CanvasLayer = null
var _crt_overlay: CanvasLayer = null
var _crt_on: bool = false
var _campaign_mode: bool = false
var _stage_mode: String = ""          # 'campaign' | 'frontier' | ''
var _stage_index: int = -1
## stage_id -> display_name overrides for HUD area labels (campaign stages).
var _hud_area_names: Dictionary = {}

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
	players_root.z_index = 10
	add_child(players_root)

	stage_root = Node2D.new()
	stage_root.name = "StageRoot"
	add_child(stage_root)

	lobby_ui = (load(LOBBY_UI_SCRIPT_PATH) as GDScript).new()
	lobby_ui.host_requested.connect(_on_host_requested)
	lobby_ui.start_campaign_requested.connect(_on_start_campaign_requested)
	lobby_ui.start_frontier_requested.connect(_on_start_frontier_requested)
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
	# Pause / Stage Switcher overlay toggle (Start on Steam Deck, Escape).
	if Input.is_action_just_pressed("pause") and not bool(_net.get("is_dedicated_server")):
		_toggle_pause_overlay()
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
	if _hud_area_names.has(area_id):
		display_name = str(_hud_area_names[area_id])
	elif _registry != null and _registry.has_area(area_id):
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
	if _host_lan(player_name, room_name, port, rules):
		_build_world()
		_sync_player_nodes()
		lobby_ui.hide()
		game_hud.show()

## Shared LAN-host path. Returns true when hosting succeeded. Used by the
## M10 host button AND the new campaign/frontier launch buttons WITHOUT
## double-firing (lobby only emits one signal per press).
func _host_lan(player_name: String, room_name: String, port: int, rules: Dictionary) -> bool:
	if bool(_net.is_hosting):
		return true
	var err: Error = _net.host_game(player_name, port, room_name, false)
	if err != OK:
		lobby_ui.call("set_status", "Host failed (port %d in use?)." % port)
		return false
	_net.set_party_rules(rules)
	_net.start_lan_broadcast(port)
	_sync_player_nodes()
	return true

func _on_start_campaign_requested(player_name: String, room_name: String, port: int, rules: Dictionary) -> void:
	if _campaign_mode and _stage_index >= 0:
		return # guard against double-run
	_campaign_mode = true
	_stage_mode = "campaign"
	_host_lan(player_name, room_name, port, rules)
	lobby_ui.hide()
	game_hud.show()
	if not load_campaign_stage(0):
		lobby_ui.call("set_status", "Failed to load World 1-1.")

func _on_start_frontier_requested(_player_name: String, port: int) -> void:
	_stage_mode = "frontier"
	if not bool(_net.is_hosting):
		_host_lan("Host", str(_net.room_name), int(port), _net.party_rules)
	lobby_ui.hide()
	game_hud.show()
	if not load_frontier_stage(0):
		lobby_ui.call("set_status", "Failed to curate AI frontier stage.")

func _on_join_requested(address: String, player_name: String, port: int) -> void:
	lobby_ui.call("set_status", "Connecting to %s:%d ..." % [address, port])
	var err: Error = _net.join_game(address, player_name, port)
	if err != OK:
		lobby_ui.call("set_status", "Join failed (ENet error %d)." % err)

func _on_warp_to_friend_requested(target_peer_id: int) -> void:
	_net.request_warp_to_friend(target_peer_id)

# -------------------------------------------------- playable stage pipeline

## Loads + activates handcrafted campaign stage `stage_index` (0 = World 1-1
## Yoshi's Meadow) from CampaignManifestScript.get_all_stage_paths() — all 65 stages.
func load_campaign_stage(stage_index: int) -> bool:
	var paths: Array[String] = CampaignManifestScript.get_all_stage_paths()
	if stage_index < 0 or stage_index >= paths.size():
		return false
	var data: Dictionary = StageLoaderScript.load_stage_json(paths[stage_index])
	if data.is_empty():
		return false
	_stage_mode = "campaign"
	_stage_index = stage_index
	return _activate_stage(data)

## Curates (host) and activates AI Frontier stage `frontier_index`.
func load_frontier_stage(frontier_index: int) -> bool:
	if _frontier_manager == null:
		_frontier_manager = AiFrontierManagerScript.new()
		_frontier_manager.name = "AiFrontierManager"
		add_child(_frontier_manager)
	var record: Dictionary = _frontier_manager.call("host_get_or_generate_stage", frontier_index)
	if record.is_empty():
		return false
	_stage_mode = "frontier"
	_stage_index = frontier_index
	return _activate_stage(record["stage_data"] as Dictionary)

## Core activation: swaps the active StageRoot child for `data` with 16-bit
## tile visuals + parallax, plays biome music, teleports the local player to
## the spawn point, refreshes the HUD, and wires GoalPost stage completion.
func _activate_stage(data: Dictionary) -> bool:
	if stage_root == null or data.is_empty():
		return false
	# Clear any previous active stage (and its parallax backdrop).
	for child in stage_root.get_children():
		stage_root.remove_child(child)
		child.free()
	# M69 16x16 auto-tiled TileVisuals art overlay + M67 autumn palette.
	data["tile_visuals"] = true
	var world_state := get_node_or_null("/root/WorldState") as Node
	if world_state != null:
		data["autumn"] = bool(world_state.get("autumn_palette_unlocked"))
	var biome := str(data.get("biome", "meadow"))
	# Parallax backdrop behind the stage (child order = draw order).
	stage_root.add_child(ParallaxBgBuilderScript.build_parallax(biome, bool(data.get("autumn", false))))
	var stage: Node2D = StageLoaderScript.instantiate_stage(data)
	if stage == null:
		return false
	stage_root.add_child(stage)
	# Wire the flagpole GoalPost: fanfare SFX + exit unlock + next-stage advance.
	var stage_id := str(data.get("id", "stage"))
	var display_name := str(data.get("display_name", stage_id))
	_hud_area_names[stage_id] = display_name
	_connect_goal_post(stage)
	# Biome music + SFX area context.
	var audio := get_node_or_null("/root/AudioManager") as Node
	if audio != null:
		audio.call("set_current_area", stage_id)
		if BIOME_MUSIC.has(biome):
			audio.call("play_area_music", str(BIOME_MUSIC[biome]))
	# Spawn + camera: teleport the local player into the fresh stage.
	var size_tiles: Array = data.get("size_tiles", [40, 34])
	var bounds := Rect2(Vector2.ZERO, Vector2(float(int(size_tiles[0])) * 16.0, float(int(size_tiles[1])) * 16.0))
	var spawn: Array = (data.get("spawns", {}) as Dictionary).get("default", [4, 30])
	var spawn_pos := Vector2(float(int(spawn[0])) * 16.0 + 8.0, float(int(spawn[1])) * 16.0)
	var local_player := _get_local_player()
	if local_player != null:
		local_player.call("teleport_to_area", stage_id, spawn_pos, bounds)
		var camera := local_player.get_node_or_null("Camera2D") as Camera2D
		if camera != null and camera.is_inside_tree():
			camera.make_current()
		_update_hud_for_local(local_player)
	elif game_hud != null:
		game_hud.call("update_local_stats", display_name, 0, 0.0)
	return true

## Finds GoalPost children in a fresh stage and advances to the next stage.
func _connect_goal_post(stage: Node) -> void:
	for child in stage.get_children():
		if child.has_signal("stage_cleared"):
			child.connect("stage_cleared",
				func(_peer_id: int, cleared_stage: String, _bonus: int, _bg: bool) -> void:
					_on_campaign_stage_cleared(cleared_stage))
		if child.get_child_count() > 0 and not (child is Area2D):
			_connect_goal_post(child)

func _on_campaign_stage_cleared(_stage_id: String) -> void:
	var audio := get_node_or_null("/root/AudioManager") as Node
	if audio != null:
		audio.call("play_sfx", "goal_fanfare") # '' area = global fanfare
	var world_state := get_node_or_null("/root/WorldState") as Node
	if world_state != null:
		world_state.call("unlock_exit", _stage_id, "normal", _local_peer_id())
	if _stage_mode == "frontier":
		call_deferred("_advance_to", _stage_index + 1)
	elif _stage_mode == "campaign":
		var paths: Array[String] = CampaignManifestScript.get_all_stage_paths()
		if _stage_index < paths.size() - 1:
			call_deferred("_advance_to", _stage_index + 1)

func _advance_to(index: int) -> void:
	if _stage_mode == "frontier":
		load_frontier_stage(index)
	else:
		load_campaign_stage(index)

# ---------------------------------------------- pause / stage switcher overlay

## Gamepad-navigable Pause / Stage Switcher (Start on Steam Deck, Escape).
## Buttons: Resume, Next Stage, Previous Stage, Endless Star Road (AI),
## Toggle CRT Filter, Return to Lobby.
func _toggle_pause_overlay() -> void:
	if _pause_overlay == null:
		_build_pause_overlay()
	var opening := not _pause_overlay.visible
	_pause_overlay.visible = opening
	if opening:
		(_pause_overlay.get_node("Center/VBox/ResumeButton") as Button).grab_focus()

func _build_pause_overlay() -> void:
	_pause_overlay = CanvasLayer.new()
	_pause_overlay.name = "PauseOverlay"
	_pause_overlay.layer = 20
	_pause_overlay.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.name = "Center"
	_pause_overlay.add_child(center)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#101820")
	sb.border_color = Color("#f8d830")
	sb.set_border_width_all(2)
	sb.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.name = "VBox"
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var title := Label.new()
	title.text = "PAUSE / STAGE SWITCHER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color("#f8d830"))
	box.add_child(title)
	_add_pause_button(box, "ResumeButton", "Resume", _toggle_pause_overlay)
	_add_pause_button(box, "NextStageButton", "Next Stage",
		func() -> void: _switch_stage(1))
	_add_pause_button(box, "PrevStageButton", "Previous Stage",
		func() -> void: _switch_stage(-1))
	_add_pause_button(box, "FrontierButton", "Endless Star Road (AI)",
		func() -> void: load_frontier_stage(0); _toggle_pause_overlay())
	_add_pause_button(box, "CrtButton", "Toggle CRT Filter",
		func() -> void:
			if _crt_overlay == null:
				_crt_overlay = DisplayScalerScript.create_crt_overlay(false)
				add_child(_crt_overlay)
			_crt_on = not _crt_on
			DisplayScalerScript.set_crt_enabled(_crt_overlay, _crt_on))
	_add_pause_button(box, "LobbyButton", "Return to Lobby",
		func() -> void:
			_toggle_pause_overlay()
			lobby_ui.show()
			game_hud.hide())
	add_child(_pause_overlay)

func _is_crt_active() -> bool:
	return _crt_on

func _switch_stage(direction: int) -> void:
	_toggle_pause_overlay()
	if _stage_mode == "":
		return
	if _stage_mode == "campaign":
		var paths: Array[String] = CampaignManifestScript.get_all_stage_paths()
		load_campaign_stage(clampi(_stage_index + direction, 0, paths.size() - 1))
	else:
		load_frontier_stage(maxi(0, _stage_index + direction))

func _add_pause_button(parent: VBoxContainer, node_name: String, text: String, handler: Callable) -> void:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	button.pressed.connect(handler)
	parent.add_child(button)
