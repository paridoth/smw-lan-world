extends CanvasLayer
class_name PauseMenu

## M58 Non-Blocking Pause Menu, World Checklist & Host Rules Editor.
## CRITICAL LAN RULE: opening this menu NEVER pauses the SceneTree — every
## other player on LAN keeps playing uninterrupted while one player menus.

signal menu_toggled(is_open: bool)
signal return_to_overworld_requested()
signal disconnect_requested()
signal party_rule_toggled(key: String, value: bool)
signal save_world_requested()

## All NetworkManager party_rules keys exposed as host-editable checkboxes.
const PARTY_RULE_KEYS: Array[String] = [
	"player_head_bounce",
	"player_solid_collision",
	"player_grab_throw",
	"shared_pickups",
	"friendly_shell_hits",
	"allow_warp_to_friend",
	"coop_assist_respawn",
	"pvp_tag_mode"
]

var is_open: bool = false
var is_host_mode: bool = false

var _progress_label: Label = null
var _rules_box: VBoxContainer = null
var _rule_checkboxes: Dictionary = {}
var _save_button: Button = null
var _rules_section: VBoxContainer = null

# ------------------------------------------------------------------ build

func _ready() -> void:
	visible = false
	layer = 10
	_build_ui()

func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#101820")
	style.border_color = Color("#f8d830")
	style.set_border_width_all(2)
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(360.0, 0.0)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "PAUSED (LAN LIVE)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	vbox.add_child(title)

	_progress_label = Label.new()
	_progress_label.text = "World progress: …"
	_progress_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_progress_label)

	var resume := Button.new()
	resume.text = "Resume"
	resume.pressed.connect(close_menu)
	vbox.add_child(resume)

	var overworld := Button.new()
	overworld.text = "Return to Overworld"
	overworld.pressed.connect(func() -> void: return_to_overworld_requested.emit())
	vbox.add_child(overworld)

	_save_button = Button.new()
	_save_button.text = "Save World"
	_save_button.visible = false
	_save_button.pressed.connect(func() -> void: save_world_requested.emit())
	vbox.add_child(_save_button)

	var disconnect := Button.new()
	disconnect.text = "Disconnect"
	disconnect.pressed.connect(func() -> void: disconnect_requested.emit())
	vbox.add_child(disconnect)

	_rules_section = VBoxContainer.new()
	_rules_section.visible = false
	vbox.add_child(_rules_section)

	var rules_title := Label.new()
	rules_title.text = "Host Party Rules"
	rules_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rules_section.add_child(rules_title)

	_rules_box = VBoxContainer.new()
	_rules_section.add_child(_rules_box)
	for key in PARTY_RULE_KEYS:
		var box := CheckBox.new()
		box.text = key
		box.toggled.connect(_on_rule_toggled.bind(key))
		_rule_checkboxes[key] = box
		_rules_box.add_child(box)

func _on_rule_toggled(pressed: bool, key: String) -> void:
	apply_host_rule_toggle(key, pressed)

# ------------------------------------------------------------------ public API

func open_menu(world_state: Node = null, network_manager: Node = null) -> void:
	is_open = true
	visible = true
	if world_state != null or network_manager != null:
		refresh_from_state(world_state, network_manager)
	_refresh_host_ui()
	# NOTE: get_tree().paused is deliberately NEVER touched — LAN stays live.
	menu_toggled.emit(true)

func close_menu() -> void:
	is_open = false
	visible = false
	menu_toggled.emit(false)

func toggle_menu(world_state: Node = null, network_manager: Node = null) -> bool:
	if is_open:
		close_menu()
	else:
		open_menu(world_state, network_manager)
	return is_open

## Pulls fresh progress + party-rule data from live WorldState / NetworkManager.
func refresh_from_state(world_state: Node, network_manager: Node) -> void:
	if world_state != null and _progress_label != null and \
			world_state.has_method("get_progress_summary"):
		var summary: Dictionary = world_state.get_progress_summary()
		_progress_label.text = "World Progress\nExits: %d / %d  •  Switch Palaces: %d / 4\nDragon Coins: %d  •  Perfect Stages: %d" % [
			int(summary.get("exits", 0)),
			int(summary.get("target_exits", 96)),
			int(summary.get("switches_unlocked", 0)),
			int(summary.get("dragon_coins", 0)),
			int(summary.get("perfect_stages", 0)),
		]
	if network_manager != null and _rule_checkboxes.size() > 0:
		var rules: Dictionary = network_manager.party_rules
		for key in PARTY_RULE_KEYS:
			if not rules.has(key):
				continue
			var box = _rule_checkboxes[key]
			box.set_pressed_no_signal(bool(rules[key]))

## Host-only rule toggle. Returns false when this menu is not in host mode;
## otherwise syncs the checkbox, calls network_manager.set_party_rule (when
## present) and emits party_rule_toggled(key, value).
func apply_host_rule_toggle(key: String, value: bool, network_manager: Node = null) -> bool:
	if not is_host_mode:
		return false
	if _rule_checkboxes.has(key):
		var box = _rule_checkboxes[key]
		box.set_pressed_no_signal(value)
	if network_manager != null and network_manager.has_method("set_party_rule"):
		network_manager.set_party_rule(key, value)
	party_rule_toggled.emit(key, value)
	return true

# ------------------------------------------------------------------ internals

func _refresh_host_ui() -> void:
	if _rules_section == null or _save_button == null:
		return
	_rules_section.visible = is_host_mode
	_save_button.visible = is_host_mode