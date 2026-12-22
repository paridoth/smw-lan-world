extends SceneTree

## M75 — Full Gamepad Support & Remappable Controls. Verifies:
##   - every canonical action has default keyboard AND joypad bindings
##   - remap_key swaps the keyboard binding while preserving joypad bindings
##   - remap_joy_button swaps the joypad button binding while preserving keys
##   - save/reset/load round-trip restores KEY_U + JOY_BUTTON_RIGHT_SHOULDER

const SAVE_PATH := "user://test_m75_controls.json"
const ACTIONS: Array[String] = [
	"move_left", "move_right", "move_up", "move_down",
	"jump", "spin_jump", "run_grab", "fire_cape", "reserve_item", "pause",
]

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

# Frame-2 runner: let autoloads settle before exercising the InputConfig API.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M75")
			quit(0)
		else:
			push_error("M75 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	var ic: Node = root.get_node_or_null("InputConfig")
	if ic == null:
		ic = load("res://autoload/input_config.gd").new()
		root.add_child(ic)
	_check(ic != null, "InputConfig autoload available")

	# --- defaults: both keyboard and joypad bindings present -----------------
	for action_name in ACTIONS:
		var tag := "default:%s" % action_name
		_check(InputMap.has_action(action_name), "%s: action exists" % tag)
		var has_key := false
		var has_joy := false
		for ev in InputMap.action_get_events(action_name):
			if ev is InputEventKey and (ev as InputEventKey).physical_keycode != KEY_NONE:
				has_key = true
			elif ev is InputEventJoypadButton:
				has_joy = true
			elif ev is InputEventJoypadMotion:
				has_joy = true
		_check(has_key, "%s: has keyboard binding" % tag)
		_check(has_joy, "%s: has joypad binding" % tag)

	var emitted: Array[String] = []
	var cb := func(action: String) -> void:
		emitted.append(action)
	ic.connect("bindings_changed", cb)

	# --- remap_key('jump', KEY_U): keys replaced, joypad preserved ------------
	var jump_events_before: Array[InputEvent] = InputMap.action_get_events("jump")
	var joy_before := _joy_buttons_of(jump_events_before)
	_check(joy_before.has(JOY_BUTTON_A), "default 'jump' includes JOY_BUTTON_A")
	emitted.clear()
	_check(bool(ic.remap_key("jump", KEY_U)), "remap_key('jump', KEY_U) returns true")
	_check(emitted == ["jump"], "bindings_changed emitted for 'jump'")
	var jump_events_after: Array[InputEvent] = InputMap.action_get_events("jump")
	var after_keys := _keys_of(jump_events_after)
	_check(after_keys == [KEY_U], "'jump' keyboard binding is now only KEY_U")
	_check(_joy_buttons_of(jump_events_after) == joy_before, "'jump' joypad bindings preserved")
	_check(ic.remap_key("no_such_action", KEY_U) == false, "remap_key rejects unknown action")

	# --- remap_joy_button('spin_jump', RIGHT_SHOULDER): buttons replaced ------
	var spin_keys_before := _keys_of(InputMap.action_get_events("spin_jump"))
	_check(spin_keys_before.has(KEY_E), "default 'spin_jump' includes KEY_E")
	emitted.clear()
	_check(bool(ic.remap_joy_button("spin_jump", JOY_BUTTON_RIGHT_SHOULDER)),
		"remap_joy_button('spin_jump', RIGHT_SHOULDER) returns true")
	_check(emitted == ["spin_jump"], "bindings_changed emitted for 'spin_jump'")
	var spin_events_after: Array[InputEvent] = InputMap.action_get_events("spin_jump")
	_check(_joy_buttons_of(spin_events_after) == [JOY_BUTTON_RIGHT_SHOULDER],
		"'spin_jump' joypad button is now only RIGHT_SHOULDER")
	_check(_keys_of(spin_events_after) == spin_keys_before, "'spin_jump' keyboard bindings intact")

	# --- save / reset / load round-trip ---------------------------------------
	_check(bool(ic.save_bindings(SAVE_PATH)), "save_bindings writes test file")
	_check(FileAccess.file_exists(SAVE_PATH), "saved JSON file exists on disk")

	ic.reset_defaults()
	var jump_keys_reset := _keys_of(InputMap.action_get_events("jump"))
	_check(jump_keys_reset.has(KEY_SPACE), "reset_defaults restores KEY_SPACE on 'jump'")
	_check(not jump_keys_reset.has(KEY_U), "reset_defaults removes remapped KEY_U")
	_check(_joy_buttons_of(InputMap.action_get_events("spin_jump")).has(JOY_BUTTON_Y),
		"reset_defaults restores JOY_BUTTON_Y on 'spin_jump'")

	var dict: Dictionary = ic.get_action_bindings_dict()
	_check((dict["jump"]["keys"] as Array).has(int(KEY_SPACE)), "bindings dict reports default jump keys")

	emitted.clear()
	_check(bool(ic.load_bindings(SAVE_PATH)), "load_bindings restores saved file")
	_check(emitted.has("jump") and emitted.has("spin_jump"),
		"load_bindings emits bindings_changed per action")
	_check(_keys_of(InputMap.action_get_events("jump")) == [KEY_U],
		"loaded 'jump' keyboard binding is KEY_U again")
	_check(_joy_buttons_of(InputMap.action_get_events("spin_jump")) == [JOY_BUTTON_RIGHT_SHOULDER],
		"loaded 'spin_jump' joypad button is RIGHT_SHOULDER again")

	# cleanup: remove temp file and restore pristine defaults
	var err := DirAccess.remove_absolute(SAVE_PATH)
	_check(err == OK, "temp save file cleaned up")
	ic.reset_defaults()
	_check(_keys_of(InputMap.action_get_events("jump")).has(KEY_SPACE),
		"final reset_defaults leaves pristine jump binding")

	return false

func _keys_of(events: Array[InputEvent]) -> Array[int]:
	var out: Array[int] = []
	for ev in events:
		if ev is InputEventKey:
			out.append(int((ev as InputEventKey).physical_keycode))
	return out

func _joy_buttons_of(events: Array[InputEvent]) -> Array[int]:
	var out: Array[int] = []
	for ev in events:
		if ev is InputEventJoypadButton:
			out.append(int((ev as InputEventJoypadButton).button_index))
	return out

func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("  [M75] " + msg)
	_ok = _ok and cond