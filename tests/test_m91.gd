extends SceneTree

## M91 — Dedicated server admin CLI & status dashboard test.

const CLI_SCRIPT := "res://scripts/server/dedicated_admin_cli.gd"
const STATUS_PATH := "user://test_m91_status.json"

var _ran: bool = false
var _frames: int = 0


func _initialize() -> void:
	pass


func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2 or _ran:
		return false
	_ran = true
	_run_tests()
	return true


# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var ok := true
	var CliScript: Script = load(CLI_SCRIPT)
	if CliScript == null:
		print("FAIL: could not load dedicated admin CLI script")
		_finish(false)
		return
	var cli: Node = CliScript.new()
	root.add_child(cli)

	# --- peer registry ---
	cli.call("register_peer", 10, "mario")
	cli.call("register_peer", 11, "luigi")
	cli.call("register_peer", 12, "peach")
	var peers: Dictionary = cli.get("connected_peers")
	if peers.size() != 3:
		print("FAIL: expected 3 registered peers, got ", peers.size())
		ok = false

	# --- help ---
	var res: Dictionary = cli.call("execute_command", "help")
	if not bool(res["ok"]) or String(res["output"]).find("kick") == -1:
		print("FAIL: help command broken")
		ok = false

	# --- status ---
	res = cli.call("execute_command", "status")
	if not bool(res["ok"]) or res.get("snapshot") == null:
		print("FAIL: status command broken")
		ok = false
	else:
		var snap: Dictionary = res["snapshot"]
		if int(snap["player_count"]) != 3 or int(snap["max_players"]) != 16:
			print("FAIL: status snapshot wrong player_count/max_players")
			ok = false

	# --- players ---
	res = cli.call("execute_command", "players")
	if not bool(res["ok"]) or String(res["output"]).find("luigi") == -1:
		print("FAIL: players listing missing peers")
		ok = false

	# --- rule change ---
	var kicked_log: Array[Dictionary] = []
	cli.connect("rule_changed", func(key: String, value: Variant) -> void:
		if key == "friendly_fire" and bool(value):
			kicked_log.append({"key": key})
	)
	res = cli.call("execute_command", "rules friendly_fire true")
	if not bool(res["ok"]):
		print("FAIL: rules command rejected")
		ok = false
	var rules: Dictionary = cli.get("rules")
	if bool(rules.get("friendly_fire", false)) != true or kicked_log.is_empty():
		print("FAIL: rule not updated / rule_changed not emitted")
		ok = false

	# --- event ---
	var events: Array[Dictionary] = []
	cli.connect("event_requested", func(event_type: String, area_id: String) -> void:
		events.append({"type": event_type, "area": area_id})
	)
	res = cli.call("execute_command", "event golden_coin_rush w1_1_meadow_1")
	if not bool(res["ok"]) or events.is_empty() or str(events[0]["type"]) != "golden_coin_rush" \
			or str(events[0]["area"]) != "w1_1_meadow_1":
		print("FAIL: event command / event_requested signal broken")
		ok = false

	# --- save ---
	var saved: Array[int] = []
	cli.connect("save_requested", func() -> void: saved.append(1))
	res = cli.call("execute_command", "save")
	if not bool(res["ok"]) or saved.is_empty():
		print("FAIL: save command / save_requested signal broken")
		ok = false

	# --- kick ---
	var kicked: Array[Dictionary] = []
	cli.connect("peer_kicked", func(peer_id: int, reason: String) -> void:
		kicked.append({"id": peer_id, "reason": reason})
	)
	res = cli.call("execute_command", "kick 11 afk")
	if not bool(res["ok"]):
		print("FAIL: kick command rejected valid peer")
		ok = false
	if cli.get("connected_peers").has(11):
		print("FAIL: peer 11 still registered after kick")
		ok = false
	if kicked.is_empty() or int(kicked[0]["id"]) != 11 or str(kicked[0]["reason"]) != "afk":
		print("FAIL: peer_kicked signal not emitted correctly")
		ok = false

	# --- unknown command ---
	res = cli.call("execute_command", "frobnicate")
	if bool(res["ok"]) or String(res["output"]).find("Unknown command") == -1:
		print("FAIL: unknown command should return ok=false")
		ok = false

	# --- JSON snapshot ---
	if not bool(cli.call("write_status_json", STATUS_PATH)):
		print("FAIL: write_status_json returned false")
		ok = false
	else:
		var f := FileAccess.open(STATUS_PATH, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(f.get_as_text()) if f else null
		f = null
		if not (parsed is Dictionary) or int(parsed["player_count"]) != 2:
			print("FAIL: status JSON invalid or player_count != 2")
			ok = false
		DirAccess.remove_absolute(ProjectSettings.globalize_path(STATUS_PATH))

	# --- systemd unit template ---
	var unit := FileAccess.open("res://deploy/smw-lan-server.service", FileAccess.READ)
	if unit == null:
		print("FAIL: deploy/smw-lan-server.service missing")
		ok = false
	else:
		var text := unit.get_as_text()
		unit = null
		if text.find("--headless") == -1 or text.find("--server") == -1:
			print("FAIL: systemd unit lacks --headless/--server")
			ok = false

	cli.free()
	_finish(ok)


func _finish(success: bool) -> void:
	if success:
		print("PASS: M91")
		quit(0)
	else:
		print("FAIL: M91")
		quit(1)