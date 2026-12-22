extends Area2D
class_name WarpPortal

## Bidirectional warp portal (M05): SMW-style pipes & doors that move an
## individual player between areas via NetworkManager.request_area_warp().
## Each peer has its own cooldown so spamming Down/Interact can't teleport-loop.

signal warp_triggered(player: Node, target_area: String, target_spawn: String)

@export var portal_name: String = ""
@export var target_area: String = ""
@export var target_spawn: String = "default"
@export var style: String = "pipe_down"  # 'pipe_down', 'pipe_up', 'door'
@export var label_text: String = ""
@export var cooldown_sec: float = 0.6

var _cooldowns: Dictionary = {}  # peer_id (int) -> remaining seconds
var _overlapping_players: Array[Node] = []

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 16  # Layer 5: Interactable
	collision_mask = 4    # Layer 3: Player
	monitoring = true
	monitorable = true
	name = portal_name if not portal_name.is_empty() else name

	_build_collision_shape()
	_build_visuals()
	_build_label()

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _process(delta: float) -> void:
	var expired: Array[int] = []
	for peer_id in _cooldowns:
		var remaining: float = float(_cooldowns[peer_id]) - delta
		if remaining <= 0.0:
			expired.append(int(peer_id))
		else:
			_cooldowns[peer_id] = remaining
	for peer_id in expired:
		_cooldowns.erase(peer_id)

# ------------------------------------------------------------------ public API

## Reads an AreaBuilder warp anchor dict ({name, pos, target_area,
## target_spawn, style, label}) and applies it to this portal.
func setup(config: Dictionary) -> void:
	portal_name = str(config.get("name", ""))
	target_area = str(config.get("target_area", ""))
	target_spawn = str(config.get("target_spawn", "default"))
	label_text = str(config.get("label", ""))
	var cfg_style := str(config.get("style", "pipe_down"))
	# AreaBuilder uses the generic "pipe" style; default pipes go down.
	if cfg_style == "pipe":
		cfg_style = "pipe_down"
	style = cfg_style
	var pos_value: Variant = config.get("pos")
	if pos_value is Vector2:
		position = pos_value
	if not portal_name.is_empty():
		name = portal_name
	_refresh_label()

func can_activate_for(peer_id: int) -> bool:
	return not _cooldowns.has(peer_id)

## Attempts to warp `player` through this portal. Returns true on success.
func try_activate_for_player(player: Node, input_down: bool, input_interact: bool, network_manager: Node = null) -> bool:
	if player == null or target_area.is_empty():
		return false

	# Trigger-input matching (classic SMW semantics).
	var matches_input := false
	match style:
		"pipe_down":
			matches_input = input_down
		"door", "pipe_up":
			matches_input = input_interact
	if not matches_input:
		return false

	var peer_id: int = 1
	var peer_variant: Variant = player.get("peer_id")
	if peer_variant != null and typeof(peer_variant) == TYPE_INT:
		peer_id = int(peer_variant)
	elif player.has_meta("peer_id"):
		peer_id = int(player.get_meta("peer_id"))

	if not can_activate_for(peer_id):
		return false

	var net := network_manager
	if net == null:
		net = get_node_or_null("/root/NetworkManager")
	if net == null:
		return false

	_cooldowns[peer_id] = cooldown_sec
	net.request_area_warp(target_area, target_spawn)
	warp_triggered.emit(player, target_area, target_spawn)
	return true

## Instantiates one WarpPortal per warp anchor entry of an AreaBuilder-built
## area node and parents them to it. Returns the created portals.
static func spawn_warps_for_area(area_node: Node2D) -> Array[WarpPortal]:
	var warps: Array[WarpPortal] = []
	if area_node == null:
		return warps
	var anchors: Dictionary = area_node.get_meta("layout_anchors", {})
	var entries: Array = anchors.get("warps", []) if anchors.has("warps") else []
	for entry in entries:
		var cfg: Dictionary = entry
		var portal := WarpPortal.new()
		area_node.add_child(portal)  # _ready() runs here (parent is in tree)
		portal.setup(cfg)
		warps.append(portal)
	return warps

# ------------------------------------------------------------------ signals

func _on_body_entered(body: Node) -> void:
	if not _overlapping_players.has(body):
		_overlapping_players.append(body)

func _on_body_exited(body: Node) -> void:
	_overlapping_players.erase(body)

# ------------------------------------------------------------------ construction

func _build_collision_shape() -> void:
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	if style == "door":
		rect.size = Vector2(24.0, 36.0)
	else:
		rect.size = Vector2(32.0, 40.0)
	shape.shape = rect
	shape.position = Vector2(0.0, -rect.size.y * 0.5 + 8.0)
	add_child(shape)

func _build_visuals() -> void:
	match style:
		"door":
			_build_door_visuals()
		_:
			_build_pipe_visuals()

func _build_pipe_visuals() -> void:
	var green := Color("#2ea834")
	var dark := green.darkened(0.35)
	var light := Color("#7ce87c")

	# Shaft body (32 wide, sits on the ground line).
	_rect(Vector2(-16.0, -28.0), Vector2(32.0, 28.0), green)
	# Rim lip (wider than the shaft, classic SMW pipe mouth).
	_rect(Vector2(-20.0, -40.0), Vector2(40.0, 12.0), dark)
	_rect(Vector2(-18.0, -39.0), Vector2(36.0, 10.0), green)
	# Vertical highlight stripe for the retro sheen.
	_rect(Vector2(-12.0, -28.0), Vector2(4.0, 26.0), light)

func _build_door_visuals() -> void:
	var wood := Color("#a06028")
	var dark_wood := wood.darkened(0.4)
	var panel := Color("#c88040")

	# Wooden frame + recessed panel + brass knob.
	_rect(Vector2(-12.0, -36.0), Vector2(24.0, 36.0), dark_wood)
	_rect(Vector2(-9.0, -33.0), Vector2(18.0, 33.0), wood)
	_rect(Vector2(-7.0, -31.0), Vector2(14.0, 29.0), panel)
	_rect(Vector2(4.0, -19.0), Vector2(3.0, 3.0), Color("#f8d830"))

func _rect(pos: Vector2, size: Vector2, color: Color) -> void:
	var r := ColorRect.new()
	r.position = pos
	r.size = size
	r.color = color
	add_child(r)

func _build_label() -> void:
	var label := Label.new()
	label.name = "WarpLabel"
	label.position = Vector2(-80.0, -64.0)
	label.size = Vector2(160.0, 16.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)
	_refresh_label()

func _refresh_label() -> void:
	var label := get_node_or_null("WarpLabel") as Label
	if label != null:
		label.text = label_text if not label_text.is_empty() else target_area