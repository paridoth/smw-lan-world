extends CanvasLayer

## M10 — Compact in-game HUD: area / coins / P-Meter readout, friend roster
## with warp-to-friend buttons, and a control-hint strip.

signal warp_to_friend_requested(target_peer_id: int)

var _area_label: Label
var _coins_label: Label
var _p_meter_bar: ProgressBar
var _roster_box: VBoxContainer
var _hint_label: Label
# M20: classic SMW Reserve Item Box (top-center).
var _reserve_panel: ColorRect
var _reserve_label: Label

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	layer = 5
	_build_ui()

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top-left stats stack.
	var stats_box := VBoxContainer.new()
	stats_box.position = Vector2(8.0, 6.0)
	stats_box.add_theme_constant_override("separation", 2)
	root.add_child(stats_box)

	_area_label = Label.new()
	_area_label.text = "Area: -"
	stats_box.add_child(_area_label)

	_coins_label = Label.new()
	_coins_label.text = "Coins: 0"
	stats_box.add_child(_coins_label)

	_p_meter_bar = ProgressBar.new()
	_p_meter_bar.min_value = 0.0
	_p_meter_bar.max_value = 100.0
	_p_meter_bar.value = 0.0
	_p_meter_bar.show_percentage = false
	_p_meter_bar.custom_minimum_size = Vector2(96.0, 8.0)
	stats_box.add_child(_p_meter_bar)

	# Top-right friend roster column (right-anchored).
	_roster_box = VBoxContainer.new()
	_roster_box.anchor_left = 1.0
	_roster_box.anchor_right = 1.0
	_roster_box.position = Vector2(-180.0, 6.0)
	_roster_box.size = Vector2(172.0, 0.0)
	_roster_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	root.add_child(_roster_box)

	# Bottom-left control hints.
	# Top-center Reserve Item Box (classic SMW held-item readout).
	_reserve_panel = ColorRect.new()
	_reserve_panel.name = "ReserveBox"
	_reserve_panel.color = Color(0.12, 0.10, 0.08, 0.85)
	_reserve_panel.position = Vector2(300.0, 4.0)
	_reserve_panel.size = Vector2(40.0, 18.0)
	root.add_child(_reserve_panel)

	_reserve_label = Label.new()
	_reserve_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reserve_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reserve_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reserve_label.text = "---"
	_reserve_panel.add_child(_reserve_label)

	_hint_label = Label.new()
	_hint_label.position = Vector2(8.0, 344.0)
	_hint_label.text = "A/D move · Space jump · Shift run · E spin · F/Down interact · C drop"
	root.add_child(_hint_label)

	for label in [_area_label, _coins_label, _hint_label, _reserve_label]:
		label.add_theme_font_size_override("font_size", 8)
	_roster_box.add_theme_font_size_override("font_size", 8)

# ------------------------------------------------------------------ public API

## Refreshes the local-player stats readout. `p_meter` is 0..100.
func update_local_stats(area_name: String, coins: int, p_meter: float) -> void:
	if _area_label != null:
		_area_label.text = "Area: " + area_name
	if _coins_label != null:
		_coins_label.text = "Coins: %d" % coins
	if _p_meter_bar != null:
		_p_meter_bar.value = clampf(p_meter, 0.0, 100.0)

## M20: refreshes the top-center Reserve Item Box label ('MUSH' | 'FIRE' |
## 'CAPE' | '---').
func update_reserve_box(item_id: String) -> void:
	if _reserve_label == null:
		return
	match item_id:
		"mushroom":
			_reserve_label.text = "MUSH"
		"fire_flower":
			_reserve_label.text = "FIRE"
		"cape_feather":
			_reserve_label.text = "CAPE"
		_:
			_reserve_label.text = "---"

## Rebuilds the friend roster. `players` maps peer_id -> {name, color, area_id, ...}.
func update_roster(players: Dictionary, local_peer_id: int, allow_warp: bool, area_registry: Node) -> void:
	if _roster_box == null:
		return
	for child in _roster_box.get_children():
		_roster_box.remove_child(child)
		child.queue_free()
	for peer_id in players:
		var info: Dictionary = players[peer_id]
		var area_id: String = str(info.get("area_id", ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		_roster_box.add_child(row)

		var text_label := Label.new()
		text_label.text = "%s — %s" % [str(info.get("name", "Player")), _area_display_name(area_registry, area_id)]
		text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text_label)

		var is_friend_elsewhere := int(peer_id) != local_peer_id and allow_warp
		if is_friend_elsewhere:
			var warp_button := Button.new()
			warp_button.text = "Warp"
			var target_id: int = int(peer_id)
			warp_button.pressed.connect(_on_warp_button_pressed.bind(target_id))
			row.add_child(warp_button)

func _area_display_name(area_registry: Node, area_id: String) -> String:
	if area_registry != null and area_registry.has_area(area_id):
		var data: Dictionary = area_registry.get_area(area_id)
		return str(data.get("display_name", area_id))
	return area_id

func _on_warp_button_pressed(target_peer_id: int) -> void:
	warp_to_friend_requested.emit(target_peer_id)