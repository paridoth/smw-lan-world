extends CanvasLayer

## M10 — Retro lobby UI: host / join controls, party-rule checkboxes,
## discovered LAN server list with one-click Join, and status feedback.

signal host_requested(player_name: String, room_name: String, port: int, rules: Dictionary)
signal join_requested(address: String, player_name: String, port: int)
# Playable Integration Pass: new launch paths (Part 1 of 2) — existing signals above stay intact for M10.
signal start_campaign_requested(player_name: String, room_name: String, port: int, rules: Dictionary)
signal start_frontier_requested(player_name: String, port: int)

var _primary_button: Button = null

const RULE_KEYS: Array[String] = [
	"player_head_bounce",
	"player_solid_collision",
	"player_grab_throw",
	"shared_pickups",
	"allow_warp_to_friend"
]

var _name_edit: LineEdit
var _room_edit: LineEdit
var _ip_edit: LineEdit
var _port_edit: LineEdit
var _rule_checks: Dictionary = {} # rule key (String) -> CheckBox
var _servers_box: VBoxContainer
var _status_label: Label

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	layer = 10
	_build_ui()
	visibility_changed.connect(_on_visibility_changed)
	_focus_primary.call_deferred()

func _build_ui() -> void:
	# Crisp retro dark backdrop covering the whole viewport.
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.05, 0.04, 0.09, 1.0)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	# CenterContainer full-rect keeps the panel crisp & centered at 640x360,
	# 1280x720 and 1280x800 (Steam Deck) without hard-coded positions.
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.name = "LobbyPanel"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.09, 0.14)
	sb.border_color = Color("#f8d830")
	sb.set_border_width_all(2)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.add_theme_font_size_override("font_size", 8)
	panel.add_child(box)

	var title := Label.new()
	title.text = "SMW LAN WORLD"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color("#f8d830"))
	box.add_child(title)

	_name_edit = _add_labeled_line_edit(box, "Player Name", "Player")
	_room_edit = _add_labeled_line_edit(box, "Room Name", "SMW LAN Party")
	_ip_edit = _add_labeled_line_edit(box, "Join IP", "127.0.0.1")
	_port_edit = _add_labeled_line_edit(box, "Port", "42420")

	# Prominent gamepad-navigable launch buttons (Steam Deck A/B friendly).
	var campaign_button := Button.new()
	campaign_button.text = "Play Campaign (Solo / Host LAN)"
	campaign_button.focus_mode = Control.FOCUS_ALL
	campaign_button.pressed.connect(_on_campaign_pressed)
	box.add_child(campaign_button)
	_primary_button = campaign_button

	var frontier_button := Button.new()
	frontier_button.text = "Endless Star Road (AI Frontier)"
	frontier_button.focus_mode = Control.FOCUS_ALL
	frontier_button.pressed.connect(_on_frontier_pressed)
	box.add_child(frontier_button)

	var join_button := Button.new()
	join_button.text = "Join LAN IP"
	join_button.focus_mode = Control.FOCUS_ALL
	join_button.pressed.connect(_on_join_pressed)
	box.add_child(join_button)

	var rules_title := Label.new()
	rules_title.text = "Party Rules"
	rules_title.add_theme_color_override("font_color", Color("#b8b8b8"))
	box.add_child(rules_title)
	for key in RULE_KEYS:
		var check := CheckBox.new()
		check.text = str(key).replace("_", " ").capitalize()
		check.button_pressed = _default_rule(str(key))
		box.add_child(check)
		_rule_checks[str(key)] = check

	var servers_title := Label.new()
	servers_title.text = "Discovered LAN Servers"
	servers_title.add_theme_color_override("font_color", Color("#b8b8b8"))
	box.add_child(servers_title)
	_servers_box = VBoxContainer.new()
	box.add_child(_servers_box)

	_status_label = Label.new()
	_status_label.text = "Ready."
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status_label)

	var footer := Label.new()
	footer.text = "Steam Deck / Gamepad: D-Pad Navigate · A Select · B Back"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_color_override("font_color", Color("#9a94b8"))
	box.add_child(footer)

# ------------------------------------------------------------------ public API

## Rebuilds the discovered-servers list from NetworkManager.discovered_servers.
func update_discovered_servers(servers: Dictionary) -> void:
	if _servers_box == null:
		return
	for child in _servers_box.get_children():
		_servers_box.remove_child(child)
		child.queue_free()
	if servers.is_empty():
		var empty := Label.new()
		empty.text = "(none found yet)"
		empty.add_theme_font_size_override("font_size", 8)
		_servers_box.add_child(empty)
		return
	for key in servers:
		var info: Dictionary = servers[key]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_servers_box.add_child(row)

		var label := Label.new()
		label.text = "%s  (%s:%d)" % [str(info.get("room_name", "LAN Party")), str(info.get("address", "?")), int(info.get("port", 42420))]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)

		var join_button := Button.new()
		join_button.text = "Join"
		var address: String = str(info.get("address", "127.0.0.1"))
		var port: int = int(info.get("port", 42420))
		join_button.pressed.connect(_on_discovered_join_pressed.bind(address, port))
		row.add_child(join_button)

func set_status(text: String) -> void:
	if _status_label != null:
		_status_label.text = text

# ------------------------------------------------------------------ internals

func _add_labeled_line_edit(parent: VBoxContainer, label_text: String, initial: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = label_text
	edit.text = initial
	parent.add_child(edit)
	return edit

func _default_rule(key: String) -> bool:
	# Prefer the live NetworkManager autoload defaults; fall back to shipped defaults.
	var nm := get_tree().root.get_node_or_null("NetworkManager")
	if nm != null:
		var rules: Dictionary = nm.get("party_rules")
		if typeof(rules) == TYPE_DICTIONARY and rules.has(key):
			return bool(rules[key])
	match key:
		"player_head_bounce":
			return true
		"player_solid_collision":
			return false
		"player_grab_throw":
			return true
		"shared_pickups":
			return false
		"allow_warp_to_friend":
			return true
	return true

func _collect_rules() -> Dictionary:
	var rules := {}
	for key in RULE_KEYS:
		var check: CheckBox = _rule_checks[key]
		rules[str(key)] = check.button_pressed
	return rules

func _resolve_port() -> int:
	if _port_edit != null and _port_edit.text.is_valid_int():
		return maxi(1, int(_port_edit.text))
	return 42420

func _on_visibility_changed() -> void:
	if visible:
		_focus_primary.call_deferred()

func _focus_primary() -> void:
	if is_inside_tree() and is_instance_valid(_primary_button):
		_primary_button.grab_focus()

func _on_campaign_pressed() -> void:
	# Single emit: main.gd hosts LAN inside the campaign handler (host_requested
	# stays for legacy/M10 callers), so no double host_requested firing.
	var rules := _collect_rules()
	start_campaign_requested.emit(_name_edit.text, _room_edit.text, _resolve_port(), rules)

func _on_frontier_pressed() -> void:
	start_frontier_requested.emit(_name_edit.text, _resolve_port())

func _on_host_pressed() -> void:
	host_requested.emit(_name_edit.text, _room_edit.text, _resolve_port(), _collect_rules())

func _on_join_pressed() -> void:
	join_requested.emit(_ip_edit.text, _name_edit.text, _resolve_port())

func _on_discovered_join_pressed(address: String, port: int) -> void:
	join_requested.emit(address, _name_edit.text, port)