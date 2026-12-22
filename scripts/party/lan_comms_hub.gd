extends Node
## M78 — LAN Comms Hub: radial quick-emotes, cross-area map pings (TTL), and a
## compact bounded chat log with sanitization. Host-authoritative-friendly: every
## send_* method is the local mirror of an RPC handler, so callers can invoke these
## directly on the receiving side.

const EMOTE_PRESETS: Array[Dictionary] = [
	{"id": "over_here", "label": "Over here!", "icon_glyph": "→"},
	{"id": "help", "label": "Need help", "icon_glyph": "?"},
	{"id": "secret", "label": "Secret?", "icon_glyph": "$"},
	{"id": "yoshi", "label": "Yoshi!", "icon_glyph": "♪"},
	{"id": "boss", "label": "Boss ahead", "icon_glyph": "!"},
	{"id": "gg", "label": "GG!", "icon_glyph": "★"},
	{"id": "hurry", "label": "Hurry up!", "icon_glyph": "»"},
	{"id": "watch_out", "label": "Watch out!", "icon_glyph": "⚠"},
]

const MAX_CHAT_HISTORY: int = 50
const MAX_MESSAGE_LEN: int = 160
const EMOTE_COOLDOWN_SEC: float = 0.75
const PING_TTL_SEC: float = 6.0

signal emote_triggered(peer_id: int, emote_id: String, area_id: String, world_pos: Vector2)
signal map_ping_placed(ping: Dictionary)
signal chat_message_received(entry: Dictionary)

var _last_emote_at: Dictionary = {} # peer_id -> float (last allowed emote time)
var _active_pings: Array[Dictionary] = []
var _chat_history: Array[Dictionary] = []


func _now(now_sec: float) -> float:
	if now_sec >= 0.0:
		return now_sec
	return Time.get_ticks_msec() / 1000.0


func _emote_id_valid(emote_id: String) -> bool:
	for preset in EMOTE_PRESETS:
		if String(preset.get("id", "")) == emote_id:
			return true
	return false


## Fire a quick-emote. Rejects unknown ids and per-peer spam within EMOTE_COOLDOWN_SEC.
func send_emote(peer_id: int, emote_id: String, area_id: String, world_pos: Vector2, now_sec: float = -1.0) -> bool:
	if not _emote_id_valid(emote_id):
		return false
	var now := _now(now_sec)
	var last := float(_last_emote_at.get(peer_id, -1000000.0))
	if now - last < EMOTE_COOLDOWN_SEC:
		return false
	_last_emote_at[peer_id] = now
	emote_triggered.emit(peer_id, emote_id, area_id, world_pos)
	return true


## Place a TTL-expiring map ping for teammates to see on the Overworld/Area map.
func send_map_ping(peer_id: int, area_id: String, map_pos: Vector2, label: String = "Ping", now_sec: float = -1.0) -> Dictionary:
	var now := _now(now_sec)
	var ping := {
		"peer_id": peer_id,
		"area_id": area_id,
		"pos": map_pos,
		"label": label,
		"created_at": now,
		"expires_at": now + PING_TTL_SEC,
	}
	_active_pings.append(ping)
	map_ping_placed.emit(ping)
	return ping


## Drop expired pings (now_sec >= expires_at) and return the still-active ones.
func get_active_pings(now_sec: float = -1.0) -> Array[Dictionary]:
	var now := _now(now_sec)
	var alive: Array[Dictionary] = []
	for ping in _active_pings:
		if now < float(ping.get("expires_at", 0.0)):
			alive.append(ping)
	_active_pings = alive
	return _active_pings


## Sanitize + record a chat line. Empty/garbage input is rejected; oversized text
## is truncated to MAX_MESSAGE_LEN; history is capped at MAX_CHAT_HISTORY entries.
func send_chat(peer_id: int, sender_name: String, text: String, now_sec: float = -1.0) -> bool:
	var rx := RegEx.new()
	rx.compile("[\\x00-\\x1F\\x7F]")
	var clean: String = rx.sub(text.strip_edges(), "", true)
	if clean.is_empty():
		return false
	if clean.length() > MAX_MESSAGE_LEN:
		clean = clean.substr(0, MAX_MESSAGE_LEN)
	var entry := {
		"peer_id": peer_id,
		"sender_name": sender_name,
		"text": clean,
		"time_sec": _now(now_sec),
	}
	_chat_history.append(entry)
	while _chat_history.size() > MAX_CHAT_HISTORY:
		_chat_history.pop_front()
	chat_message_received.emit(entry)
	return true


## Return the most recent `limit` chat entries, oldest first.
func get_chat_history(limit: int = 20) -> Array[Dictionary]:
	var start := maxi(0, _chat_history.size() - limit)
	var window: Array[Dictionary] = []
	for i in range(start, _chat_history.size()):
		window.append(_chat_history[i])
	return window


## Programmatic compact UI: 8 radial quick-emote buttons around a center plus a
## bounded chat feed underneath. Local peer id 1 is used for outgoing emotes.
func build_radial_menu_panel() -> Control:
	var panel := Panel.new()
	panel.custom_minimum_size = Vector2(320, 300)
	panel.name = "LanCommsHub"

	var center := Vector2(160, 110)
	var radius := 78.0
	var count := EMOTE_PRESETS.size()
	for i in range(count):
		var preset := EMOTE_PRESETS[i]
		var angle := TAU * float(i) / float(count) - PI / 2.0
		var btn := Button.new()
		btn.name = String(preset.get("id", "emote")) + "_Button"
		btn.text = String(preset.get("icon_glyph", "?")) + " " + String(preset.get("label", ""))
		btn.tooltip_text = String(preset.get("label", ""))
		btn.flat = false
		btn.custom_minimum_size = Vector2(110, 30)
		var pos := center + Vector2(cos(angle), sin(angle)) * radius - btn.custom_minimum_size / 2.0
		btn.position = pos
		btn.pressed.connect(_on_emote_button_pressed.bind(String(preset.get("id", ""))))
		panel.add_child(btn)

	var feed := RichTextLabel.new()
	feed.name = "ChatFeed"
	feed.scroll_following = true
	feed.selection_enabled = true
	feed.custom_minimum_size = Vector2(300, 70)
	feed.position = Vector2(10, 224)
	feed.size = Vector2(300, 70)
	for entry in get_chat_history(MAX_CHAT_HISTORY):
		feed.append_text(String(entry.get("sender_name", "?")) + ": " + String(entry.get("text", "")) + "\n")
	panel.add_child(feed)

	return panel


func _on_emote_button_pressed(emote_id: String) -> void:
	send_emote(1, emote_id, "local", Vector2.ZERO)