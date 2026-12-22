extends SceneTree

## M58 headless test: Non-Blocking Pause Menu (never pauses the SceneTree),
## world progress checklist, and host-only party rules editor.

const MENU_SCRIPT_PATH := "res://scripts/ui/pause_menu.gd"
const WORLD_STATE_SCRIPT_PATH := "res://autoload/world_state.gd"
const NETWORK_MANAGER_SCRIPT_PATH := "res://autoload/network_manager.gd"

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle one frame before building/verifying.
func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	_frames += 1
	if _frames < 2:
		return false
	_ran = true
	_run_tests()
	return true

# ------------------------------------------------------------------ helpers

func _fail(message: String) -> void:
	print("FAIL: M58 — ", message)
	_ok = false

# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var menu_script: GDScript = load(MENU_SCRIPT_PATH) as GDScript
	if menu_script == null:
		_fail("could not load pause_menu.gd")
		_finish()
		return
	var ws_script: GDScript = load(WORLD_STATE_SCRIPT_PATH) as GDScript
	var net_script: GDScript = load(NETWORK_MANAGER_SCRIPT_PATH) as GDScript
	if ws_script == null or net_script == null:
		_fail("could not load world_state.gd / network_manager.gd")
		_finish()
		return

	var ws: Node = (ws_script.new() as Node)
	root.add_child(ws)
	var net: Node = (net_script.new() as Node)
	root.add_child(net)
	var menu: CanvasLayer = (menu_script.new() as CanvasLayer)
	root.add_child(menu)

	# Seed some world progress for the checklist.
	ws.unlock_switch_palace("yellow", 1)
	ws.unlock_exit("stage_1", "normal", 1)
	ws.collect_dragon_coin("stage_1", 0)
	ws.collect_dragon_coin("stage_1", 1)

	# --- 1) open_menu: overlay shows, tree NOT paused (LAN stays live!) ---
	var toggled_events: Array = []
	menu.menu_toggled.connect(func(is_open_value: bool) -> void: \
			toggled_events.append(is_open_value))
	menu.open_menu(ws, net)
	if not bool(menu.is_open) or not menu.visible:
		_fail("open_menu should set is_open=true and visible=true")
	if self.paused:
		_fail("open_menu must NOT pause the SceneTree (LAN rule!)")

	# --- 2) Progress label reflects WorldState summary ---
	var progress_label: Label = menu.get("_progress_label") as Label
	if progress_label == null:
		_fail("menu should expose a _progress_label")
	else:
		var text := progress_label.text
		if not text.contains("1 / 96"):
			_fail("progress label should show exits '1 / 96', got '" + text + "'")
		if not text.contains("Switch Palaces: 1 / 4"):
			_fail("progress label should show switches unlocked, got '" + text + "'")
		if not text.contains("Dragon Coins: 2"):
			_fail("progress label should show dragon coin count, got '" + text + "'")

	# --- 3) Host rules editor is gated by is_host_mode ---
	menu.is_host_mode = false
	var rule_events: Array = []
	menu.party_rule_toggled.connect(func(key: String, value: bool) -> void: \
			rule_events.append([key, value]))
	if menu.apply_host_rule_toggle("shared_pickups", true, net):
		_fail("apply_host_rule_toggle should return false when not host mode")
	if bool(net.party_rules.get("shared_pickups", false)):
		_fail("non-host toggle must not mutate party rules")

	menu.is_host_mode = true
	if not menu.apply_host_rule_toggle("shared_pickups", true, net):
		_fail("apply_host_rule_toggle should return true in host mode")
	if not bool(net.party_rules.get("shared_pickups", false)):
		_fail("host toggle should update net.party_rules['shared_pickups'] to true")
	if rule_events.size() != 1:
		_fail("party_rule_toggled should emit exactly once, got " + str(rule_events.size()))
	else:
		var ev: Array = rule_events[0]
		if str(ev[0]) != "shared_pickups" or bool(ev[1]) != true:
			_fail("party_rule_toggled payload mismatch: " + str(ev))

	# --- 4) close_menu hides overlay and emits menu_toggled(false) ---
	menu.close_menu()
	if menu.is_open or menu.visible:
		_fail("close_menu should set is_open=false and visible=false")
	if toggled_events.size() != 2 or toggled_events[0] != true or toggled_events[1] != false:
		_fail("menu_toggled should emit [true, false], got " + str(toggled_events))

	menu.free()
	net.free()
	ws.free()
	_finish()

func _finish() -> void:
	if _ok:
		print("PASS: M58")
		quit(0)
	else:
		quit(1)