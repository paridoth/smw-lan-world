extends Node

## M75 — Full Gamepad Support & Remappable Controls.
## Canonical action set with clean default keyboard AND gamepad bindings,
## live runtime remapping (keyboard keys + joypad buttons), reset-to-defaults,
## and persistent JSON save/load at user://controls.json (path injectable).

signal bindings_changed(action: String)

## Left analog stick deadzone applied to axis events / polled inputs.
const STICK_DEADZONE := 0.25

# ---------------------------------------------------------------- defaults

## Default keyboard bindings per action (physical key codes).
const DEFAULT_KEY_BINDINGS: Dictionary = {
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"jump": [KEY_SPACE, KEY_Z, KEY_K],
	"spin_jump": [KEY_E, KEY_X, KEY_L],
	"run_grab": [KEY_SHIFT, KEY_J],
	"fire_cape": [KEY_F, KEY_G],
	"reserve_item": [KEY_TAB, KEY_Q],
	"pause": [KEY_ESCAPE],
}

## Default gamepad button bindings per action (SNES/Xbox/PS layout:
## A=jump, B=alt jump, X/Y alternate actions, shoulders LB/LB + RB, Start = pause).
const DEFAULT_JOY_BINDINGS: Dictionary = {
	"move_left": [JOY_BUTTON_DPAD_LEFT],
	"move_right": [JOY_BUTTON_DPAD_RIGHT],
	"move_up": [JOY_BUTTON_DPAD_UP],
	"move_down": [JOY_BUTTON_DPAD_DOWN],
	"jump": [JOY_BUTTON_A, JOY_BUTTON_B],
	"spin_jump": [JOY_BUTTON_Y, JOY_BUTTON_LEFT_SHOULDER],
	"run_grab": [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER],
	"fire_cape": [JOY_BUTTON_X],
	"reserve_item": [JOY_BUTTON_BACK],
	"pause": [JOY_BUTTON_START],
}

## Default axis bindings per action (left stick + triggers in Godot 4 are axes):
## [[axis_index, direction], ...]; direction -1 = pressed below -deadzone,
## +1 = pressed above +deadzone.
const DEFAULT_JOY_AXIS_BINDINGS: Dictionary = {
	"move_left": [[JOY_AXIS_LEFT_X, -1]],
	"move_right": [[JOY_AXIS_LEFT_X, 1]],
	"move_up": [[JOY_AXIS_LEFT_Y, -1]],
	"move_down": [[JOY_AXIS_LEFT_Y, 1]],
	"fire_cape": [[JOY_AXIS_TRIGGER_RIGHT, 1]],
	"run_grab": [[JOY_AXIS_TRIGGER_LEFT, 1]],
}

## Legacy alias actions kept so existing scripts (player.gd bootstrap etc.)
## keep working: each alias mirrors a canonical action's events.
const LEGACY_ALIASES: Dictionary = {
	"run": "run_grab",
	"interact": "fire_cape",
	"reserve_drop": "reserve_item",
	"pause_menu": "pause",
}

## Every action this node guarantees to register (canonical + aliases).
func all_action_names() -> Array[String]:
	var names: Array[String] = []
	for action_name in DEFAULT_KEY_BINDINGS:
		names.append(str(action_name))
	for alias_name in LEGACY_ALIASES:
		names.append(str(alias_name))
	return names

func _ready() -> void:
	ensure_actions()
	# Auto-restore persisted custom bindings if the player saved any.
	load_bindings("user://controls.json")

func ensure_actions() -> void:
	for action_name in all_action_names():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
	_apply_defaults(true)
	_ensure_ui_gamepad_bindings()

# ---------------------------------------------------------------- construction helpers

static func _key_event(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	return ev

static func _joy_button_event(button_index: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button_index
	# Steam Deck / Steam Input exposes virtual pads on non-zero slots; binding
	# device = -1 (ALL_DEVICES) guarantees EVERY gamepad slot is recognized.
	ev.device = -1
	return ev

static func _joy_motion_event(axis_index: JoyAxis, direction: int) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis_index
	ev.device = -1 # ALL_DEVICES (Steam Deck virtual gamepads)
	# Full +/-1.0 thresholds: Godot 4 applies the action's configured deadzone
	# (see _apply_defaults -> InputMap.action_set_deadzone) on top of this.
	ev.axis_value = -1.0 if direction < 0 else 1.0
	return ev

func _apply_defaults(only_missing: bool = true) -> void:
	for action_name in all_action_names():
		var source := str(action_name)
		if LEGACY_ALIASES.has(source):
			source = str(LEGACY_ALIASES[source])
		if only_missing and not _action_binding_is_empty(action_name):
			continue
		if InputMap.action_get_events(action_name).size() > 0:
			InputMap.action_erase_events(action_name)
		for code in DEFAULT_KEY_BINDINGS[source]:
			InputMap.action_add_event(action_name, _key_event(code as Key))
		if DEFAULT_JOY_BINDINGS.has(source):
			for button in DEFAULT_JOY_BINDINGS[source]:
				InputMap.action_add_event(action_name, _joy_button_event(button as JoyButton))
		if DEFAULT_JOY_AXIS_BINDINGS.has(source):
			for pair in DEFAULT_JOY_AXIS_BINDINGS[source]:
				InputMap.action_add_event(action_name, _joy_motion_event(pair[0] as JoyAxis, int(pair[1])))
		# Godot 4 registers stick/trigger deadzones per action; without this the
		# Steam Deck left stick & analog triggers never register motion events.
		if DEFAULT_JOY_AXIS_BINDINGS.has(source):
			InputMap.action_set_deadzone(action_name, STICK_DEADZONE)

# ---------------------------------------------------------------- Steam Deck UI gamepad support

## Godot's built-in UI actions -> joypad button bindings so the Steam Deck /
## Steam Input virtual pad can drive EVERY menu (lobby, pause overlay,
## settings). Idempotent: only appends events that aren't present yet.
const UI_JOY_BUTTON_BINDINGS: Dictionary = {
	"ui_accept": [JOY_BUTTON_A],
	"ui_cancel": [JOY_BUTTON_B],
	"ui_left": [JOY_BUTTON_DPAD_LEFT],
	"ui_right": [JOY_BUTTON_DPAD_RIGHT],
	"ui_up": [JOY_BUTTON_DPAD_UP],
	"ui_down": [JOY_BUTTON_DPAD_DOWN],
}

## Built-in UI actions -> left-stick axis bindings ([axis, direction] pairs).
const UI_JOY_AXIS_BINDINGS: Dictionary = {
	"ui_left": [[JOY_AXIS_LEFT_X, -1]],
	"ui_right": [[JOY_AXIS_LEFT_X, 1]],
	"ui_up": [[JOY_AXIS_LEFT_Y, -1]],
	"ui_down": [[JOY_AXIS_LEFT_Y, 1]],
}

func _ensure_ui_gamepad_bindings() -> void:
	for action_name in UI_JOY_BUTTON_BINDINGS:
		if not InputMap.has_action(str(action_name)):
			InputMap.add_action(str(action_name))
	for action_name in UI_JOY_BUTTON_BINDINGS:
		var existing_buttons: Array[int] = []
		for ev in InputMap.action_get_events(str(action_name)):
			if ev is InputEventJoypadButton:
				existing_buttons.append(int((ev as InputEventJoypadButton).button_index))
		for button in UI_JOY_BUTTON_BINDINGS[action_name]:
			if not existing_buttons.has(int(button)):
				InputMap.action_add_event(str(action_name), _joy_button_event(button as JoyButton))
	for action_name in UI_JOY_AXIS_BINDINGS:
		var existing_axes: Array = []
		for ev in InputMap.action_get_events(str(action_name)):
			if ev is InputEventJoypadMotion:
				var motion := ev as InputEventJoypadMotion
				existing_axes.append([int(motion.axis), signf(motion.axis_value)])
		for pair in UI_JOY_AXIS_BINDINGS[action_name]:
			var axis := int((pair as Array)[0])
			var direction := int((pair as Array)[1])
			if not existing_axes.has([axis, direction]):
				InputMap.action_add_event(str(action_name), _joy_motion_event(axis as JoyAxis, direction))
	for action_name in UI_JOY_AXIS_BINDINGS:
		InputMap.action_set_deadzone(str(action_name), STICK_DEADZONE)

func _action_binding_is_empty(action_name: String) -> bool:
	if not InputMap.has_action(action_name):
		return true
	return InputMap.action_get_events(action_name).is_empty()

# ---------------------------------------------------------------- runtime remapping API

## Replaces the keyboard binding(s) for `action` with `keycode`, preserving
## joypad bindings. Returns false for unknown actions. Emits bindings_changed.
func remap_key(action: String, keycode: Key) -> bool:
	if not InputMap.has_action(action):
		return false
	var events: Array[InputEvent] = InputMap.action_get_events(action)
	for ev in events:
		if ev is InputEventKey:
			InputMap.action_erase_event(action, ev)
	InputMap.action_add_event(action, _key_event(keycode))
	bindings_changed.emit(action)
	return true

## Replaces the joypad button binding(s) for `action` with `button_index`,
## preserving keyboard bindings (and stick axis bindings). Returns false for
## unknown actions. Emits bindings_changed.
func remap_joy_button(action: String, button_index: JoyButton) -> bool:
	if not InputMap.has_action(action):
		return false
	var events: Array[InputEvent] = InputMap.action_get_events(action)
	for ev in events:
		if ev is InputEventJoypadButton:
			InputMap.action_erase_event(action, ev)
	InputMap.action_add_event(action, _joy_button_event(button_index))
	bindings_changed.emit(action)
	return true

## Restores all default keyboard + gamepad bindings for every action.
func reset_defaults() -> void:
	for action_name in all_action_names():
		if InputMap.has_action(action_name):
			InputMap.action_erase_events(action_name)
	_apply_defaults(false)
	for action_name in all_action_names():
		bindings_changed.emit(action_name)

## Serializable map of action -> { keys: Array[int], joy_buttons: Array[int],
## axes: Array[[axis, value]] }.
func get_action_bindings_dict() -> Dictionary:
	var out: Dictionary = {}
	for action_name in all_action_names():
		if not InputMap.has_action(action_name):
			continue
		var keys: Array[int] = []
		var joy_buttons: Array[int] = []
		var axes: Array = []
		for ev in InputMap.action_get_events(action_name):
			if ev is InputEventKey and (ev as InputEventKey).physical_keycode != KEY_NONE:
				keys.append(int((ev as InputEventKey).physical_keycode))
			elif ev is InputEventJoypadButton:
				joy_buttons.append(int((ev as InputEventJoypadButton).button_index))
			elif ev is InputEventJoypadMotion:
				var motion := ev as InputEventJoypadMotion
				axes.append([int(motion.axis), motion.axis_value])
		out[action_name] = { "keys": keys, "joy_buttons": joy_buttons, "axes": axes }
	return out

## Writes current bindings to `path` as JSON. Returns success.
func save_bindings(path: String = "user://controls.json") -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("InputConfig.save_bindings: cannot open '%s'" % path)
		return false
	file.store_string(JSON.stringify(get_action_bindings_dict()))
	file.close()
	return true

## Applies bindings stored at `path`, emitting bindings_changed per action.
## Returns success (false if the file is missing/corrupt).
func load_bindings(path: String = "user://controls.json") -> bool:
	if not FileAccess.file_exists(path):
		return false
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_warning("InputConfig.load_bindings: corrupt file '%s'" % path)
		return false
	for action_name in parsed:
		if not InputMap.has_action(str(action_name)):
			InputMap.add_action(str(action_name))
		var entry: Variant = parsed[action_name]
		if not (entry is Dictionary):
			continue
		InputMap.action_erase_events(str(action_name))
		for key_code in entry.get("keys", []):
			InputMap.action_add_event(str(action_name), _key_event(int(key_code) as Key))
		for button_index in entry.get("joy_buttons", []):
			InputMap.action_add_event(str(action_name), _joy_button_event(int(button_index) as JoyButton))
		for axis_pair in entry.get("axes", []):
			if axis_pair is Array and axis_pair.size() == 2:
				InputMap.action_add_event(str(action_name),
					_joy_motion_event(int(axis_pair[0]) as JoyAxis, int(axis_pair[1])))
		bindings_changed.emit(str(action_name))
	return true