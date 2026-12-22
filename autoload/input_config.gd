extends Node

func _ready() -> void:
	ensure_actions()

func ensure_actions() -> void:
	var bindings: Dictionary = {
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"jump": [KEY_SPACE, KEY_Z, KEY_K],
		"spin_jump": [KEY_E, KEY_X, KEY_L],
		"run": [KEY_SHIFT, KEY_J],
		"interact": [KEY_F, KEY_E],
		"reserve_drop": [KEY_TAB, KEY_Q],
		"pause_menu": [KEY_ESCAPE]
	}
	for action_name in bindings:
		if InputMap.has_action(action_name):
			continue
		InputMap.add_action(action_name)
		var codes: Array = bindings[action_name]
		for code in codes:
			var ev := InputEventKey.new()
			ev.physical_keycode = code as Key
			InputMap.action_add_event(action_name, ev)