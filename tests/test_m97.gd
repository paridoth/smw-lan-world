extends SceneTree

## M97 — Playable Integration Pass verification:
##   1. InputConfig joypad bindings: device == -1 (ALL_DEVICES), axis_value
##      +/-1.0 with a registered 0.25 stick deadzone, ui_accept -> JOY_BUTTON_A.
##   2. main.tscn start_campaign_requested flow loads World 1-1 with TileVisuals,
##      ParallaxBackdrop, Player_1 (AnimatedSprite2D 'Sprite' + active Camera2D)
##      and a non-placeholder GameHUD area label.
##   3. load_frontier_stage(0) curates & activates an AI Frontier stage cleanly.

const TEST_PORT: int = 42507

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true
var _main: Node2D = null

func _initialize() -> void:
	pass

# Frame-2 runner (AGENTS.md headless-hang rule): let autoloads settle first.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M97")
			quit(0)
		else:
			push_error("M97 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	var ic: Node = root.get_node_or_null("InputConfig")
	_check(ic != null, "InputConfig autoload available")
	_verify_bindings(ic)
	_verify_campaign_launch()
	_verify_frontier_launch()

	if _main != null and is_instance_valid(_main):
		_main.free()
	return false

# ------------------------------------------------------------------ 1: bindings

func _verify_bindings(ic: Node) -> void:
	for action_name in ["move_left", "move_right", "move_up", "move_down"]:
		var tag := "bindings:%s" % action_name
		var motion_found := false
		for ev in InputMap.action_get_events(action_name):
			if ev is InputEventJoypadMotion:
				motion_found = true
				var m := ev as InputEventJoypadMotion
				_check(int(m.device) == -1, "%s: joypad motion device must be -1 (ALL_DEVICES)" % tag)
				_check(absf(m.axis_value) == 1.0 and is_finite(m.axis_value),
					"%s: axis_value must be +/-1.0" % tag)
		_check(motion_found, "%s: has a joypad motion binding" % tag)
		_check(is_equal_approx(InputMap.action_get_deadzone(action_name), 0.25),
			"%s: stick deadzone must be 0.25" % tag)

	var has_a := false
	for ev in InputMap.action_get_events("ui_accept"):
		if ev is InputEventJoypadButton and int((ev as InputEventJoypadButton).button_index) == int(JOY_BUTTON_A):
			_check(int((ev as InputEventJoypadButton).device) == -1,
				"ui_accept: JOY_BUTTON_A device must be -1")
			has_a = true
	_check(has_a, "ui_accept includes JOY_BUTTON_A for Steam Deck menus")

# ------------------------------------------------------------------ 2: campaign launch

func _verify_campaign_launch() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node2D
	_check(_main != null, "main.tscn instantiates")
	root.add_child(_main)

	var lobby := _find_signal_emitter(_main, "start_campaign_requested")
	_check(lobby != null, "lobby_ui exposes start_campaign_requested")
	if lobby == null:
		return
	lobby.emit_signal("start_campaign_requested", "DeckTester", "M97 Room", TEST_PORT, {})

	var stage_root: Node = _main.get_node_or_null("StageRoot")
	_check(stage_root != null and stage_root.get_child_count() >= 2,
		"World 1-1 activated under StageRoot (parallax + stage)")
	var has_visuals := false
	var has_parallax := false
	if stage_root != null:
		for child in stage_root.get_children():
			for sub in child.get_children():
				if str(sub.name) == "TileVisuals" and sub is TileMapLayer:
					has_visuals = true
				if str(child.name) == "ParallaxBackdrop":
					has_parallax = true
	_check(has_visuals, "stage carries M69 TileVisuals TileMapLayer")
	_check(has_parallax, "ParallaxBackdrop present behind the stage")

	var players: Node = _main.get_node_or_null("PlayersRoot")
	var player := players.get_node_or_null("Player_1") if players != null else null
	_check(player != null, "Player_1 node exists for local host peer")
	if player != null:
		var sprite := player.get_node_or_null("Sprite") as AnimatedSprite2D
		_check(sprite != null, "Player_1 has an AnimatedSprite2D named 'Sprite'")
		var camera := player.get_node_or_null("Camera2D") as Camera2D
		_check(camera != null and camera.enabled and camera.is_current(),
			"Player_1 Camera2D is enabled & current after spawn teleport")

	var hud := _find_signal_emitter(_main, "warp_to_friend_requested") as CanvasLayer
	_check(hud != null, "GameHUD present")
	if hud != null:
		var label: Label = hud.get("_area_label")
		_check(label != null and str(label.text) != "Area: -",
			"GameHUD area label shows the stage display_name (got '%s')" % (str(label.text) if label != null else "<null>"))

# ------------------------------------------------------------------ 3: frontier launch

func _verify_frontier_launch() -> void:
	if _main == null or not is_instance_valid(_main):
		_check(false, "frontier: main scene still alive")
		return
	var ok: bool = bool(_main.call("load_frontier_stage", 0))
	_check(ok, "load_frontier_stage(0) returns true")
	var stage_root: Node = _main.get_node_or_null("StageRoot")
	if stage_root != null:
		var found := false
		for child in stage_root.get_children():
			if str(child.name).begins_with("Stage_") and "frontier" in str(child.name):
				found = true
		_check(found, "AI Frontier stage node instantiated cleanly")

# ------------------------------------------------------------------ helpers

## Finds the first descendant CanvasLayer exposing `signal_name`.
func _find_signal_emitter(node: Node, signal_name: String) -> CanvasLayer:
	for child in node.get_children():
		if child is CanvasLayer and (child as CanvasLayer).has_signal(signal_name):
			return child as CanvasLayer
	var found := _find_signal_emitter_deep(node, signal_name)
	return found

func _find_signal_emitter_deep(node: Node, signal_name: String) -> CanvasLayer:
	for child in node.get_children():
		if child is CanvasLayer and (child as CanvasLayer).has_signal(signal_name):
			return child as CanvasLayer
		var deeper := _find_signal_emitter_deep(child, signal_name)
		if deeper != null:
			return deeper
	return null

func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("  [M97] " + msg)
	_ok = _ok and cond