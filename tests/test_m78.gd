extends SceneTree

## M78 — Radial Quick-Emotes, Map Pings & Compact LAN Chat. Verifies:
##   - 8 distinct emote presets exist and drive send_emote
##   - Per-peer rate limiting: +0.2s second emote rejected, +1.0s accepted
##   - Map pings TTL-expire (active at t=1.0, expired by t=8.0)
##   - Chat sanitization: empty rejected, >160 chars truncated, history capped at 50
##   - build_radial_menu_panel() constructs with 8 emote buttons and frees cleanly

const LanCommsHubScript := preload("res://scripts/party/lan_comms_hub.gd")

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("M78 FAIL: " + msg)
		_ok = false


func _initialize() -> void:
	pass


# Frame-2 runner: let autoloads settle before exercising the comms hub.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M78")
			quit(0)
		else:
			push_error("M78 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true
	_run_tests()
	return false


func _run_tests() -> void:
	var hub := LanCommsHubScript.new()
	root.add_child(hub)

	# --- Emote presets ---
	_check(hub.EMOTE_PRESETS.size() == 8, "expected 8 emote presets")
	var seen := {}
	for preset in hub.EMOTE_PRESETS:
		var pid := String(preset.get("id", ""))
		_check(not seen.has(pid), "duplicate emote id: " + pid)
		seen[pid] = true
		_check(String(preset.get("label", "")) != "", "preset missing label")
		_check(String(preset.get("icon_glyph", "")) != "", "preset missing icon_glyph")
	for required in ["over_here", "help", "secret", "yoshi", "boss", "gg", "hurry", "watch_out"]:
		_check(seen.has(required), "missing preset: " + required)

	# --- Emote rate limiting ---
	# Lambdas capture locals by value in GDScript, so log into arrays instead.
	var emote_log: Array = []
	hub.emote_triggered.connect(func(_p: int, _e: String, _a: String, _w: Vector2) -> void: emote_log.append(1))
	_check(hub.send_emote(1, "help", "Y1", Vector2.ZERO, 10.0), "first emote accepted")
	_check(emote_log.size() == 1, "emote_triggered emitted once")
	_check(not hub.send_emote(1, "gg", "Y1", Vector2.ZERO, 10.2), "second emote at +0.2s rejected (cooldown)")
	_check(hub.send_emote(1, "gg", "Y1", Vector2.ZERO, 11.0), "emote at +1.0s accepted")
	_check(not hub.send_emote(1, "bogus", "Y1", Vector2.ZERO, 12.0), "unknown emote id rejected")
	_check(hub.send_emote(2, "gg", "Y1", Vector2.ZERO, 12.0), "per-peer cooldowns independent")

	# --- Map ping TTL expiry ---
	var ping_log: Array = []
	hub.map_ping_placed.connect(func(_p: Dictionary) -> void: ping_log.append(1))
	var ping := hub.send_map_ping(3, "Y1", Vector2(512, 64), "Boss!", 20.0)
	_check(ping_log.size() == 1, "map_ping_placed emitted")
	_check(String(ping.get("label", "")) == "Boss!", "ping carries label")
	_check(float(ping.get("expires_at", 0.0)) - float(ping.get("created_at", 0.0)) >= hub.PING_TTL_SEC - 0.001, "ping TTL matches PING_TTL_SEC")
	_check(hub.get_active_pings(21.0).size() == 1, "ping active at t=21 (t+1.0)")
	_check(hub.get_active_pings(28.0).size() == 0, "ping expired by t=28 (TTL elapsed)")

	# --- Chat sanitization & history cap ---
	var chat_log: Array = []
	hub.chat_message_received.connect(func(_e: Dictionary) -> void: chat_log.append(1))
	_check(not hub.send_chat(1, "Luigi", "   ", 30.0), "whitespace-only chat rejected")
	_check(chat_log.size() == 0, "no chat emitted for empty text")
	_check(hub.send_chat(1, "Luigi", "hi\nthere\u0007!", 30.0), "valid chat accepted")
	var last: Array = hub.get_chat_history(1)
	_check(last.size() == 1 and String(last[0].get("text", "")) == "hithere!", "control chars/newlines stripped")
	_check(hub.send_chat(2, "Wario", "x".repeat(400), 30.0), "long chat accepted")
	var long_entry: Array = hub.get_chat_history(1)
	_check(long_entry.size() == 1 and String(long_entry[0].get("text", "")).length() == hub.MAX_MESSAGE_LEN, "chat truncated to MAX_MESSAGE_LEN")
	for i in range(60):
		hub.send_chat(2, "Wario", "spam %d" % i, 30.0 + float(i) * 0.01)
	_check(hub.get_chat_history(hub.MAX_CHAT_HISTORY + 10).size() == hub.MAX_CHAT_HISTORY, "history capped at MAX_CHAT_HISTORY")
	_check(hub.get_chat_history(5).size() == 5, "get_chat_history respects limit")

	# --- Radial menu panel construction ---
	var panel := hub.build_radial_menu_panel()
	root.add_child(panel)
	_check(panel is Control, "panel is a Control")
	var emote_buttons := 0
	for child in panel.get_children():
		if child is Button:
			emote_buttons += 1
	_check(emote_buttons == 8, "panel exposes 8 emote buttons, found %d" % emote_buttons)
	panel.free()

	hub.free()