extends Node

## M91 — Always-On Dedicated Server Admin CLI & Status Dashboard backend.
## Structured command parser/executor for dedicated server operators plus a
## live JSON status snapshot for external dashboards / systemd health checks.

signal command_executed(cmd: String, result: Dictionary)
signal peer_kicked(peer_id: int, reason: String)
signal rule_changed(key: String, value: Variant)
signal save_requested()
signal event_requested(event_type: String, area_id: String)

var server_name: String = 'SMW LAN World Dedicated'
var port: int = 7777
var max_players: int = 16
var uptime_sec: float = 0.0
var connected_peers: Dictionary = {} # peer_id -> { name, area_id, joined_at }
var rules: Dictionary = {
	"friendly_fire": false,
	"shared_lives": false,
	"auto_bubble": true,
	"difficulty": "normal",
}
var command_log: Array[Dictionary] = []

var _clock_start: int = 0


func _ready() -> void:
	_clock_start = Time.get_ticks_msec()


# ------------------------------------------------------------------ peers

func register_peer(peer_id: int, name: String, area_id: String = 'overworld') -> void:
	connected_peers[peer_id] = {
		"name": name,
		"area_id": area_id,
		"joined_at": Time.get_ticks_msec(),
	}


func unregister_peer(peer_id: int) -> void:
	connected_peers.erase(peer_id)


# ------------------------------------------------------------------ commands

func execute_command(raw_line: String) -> Dictionary:
	var result := _dispatch(raw_line.strip_edges())
	result["cmd"] = raw_line.strip_edges()
	command_log.append(result)
	if command_log.size() > 256:
		command_log.pop_front()
	command_executed.emit(str(result["cmd"]), result)
	return result


func _dispatch(line: String) -> Dictionary:
	var parts := line.split(" ", false)
	if parts.is_empty():
		return { "ok": true, "output": "" }
	var cmd := str(parts[0]).to_lower()
	match cmd:
		"help":
			return { "ok": true, "output": _help_text() }
		"status":
			return { "ok": true, "output": "Server status snapshot captured.", "snapshot": get_status_snapshot() }
		"players":
			return { "ok": true, "output": _players_output() }
		"kick":
			return _cmd_kick(parts)
		"rules":
			return _cmd_rules(parts)
		"save":
			save_requested.emit()
			return { "ok": true, "output": "Save requested." }
		"event":
			return _cmd_event(parts)
	return { "ok": false, "output": "Unknown command '%s'. Type 'help' for a list of commands." % cmd }


func _help_text() -> String:
	return (
		"Available commands:\n"
		+ "  help                    - List all commands\n"
		+ "  status                  - Server status + live JSON snapshot\n"
		+ "  players                 - List connected peers\n"
		+ "  kick <peer_id> [reason] - Kick a connected peer\n"
		+ "  rules <key> <value>     - Read/modify a server rule\n"
		+ "  save                    - Request a world save\n"
		+ "  event <event_type> <area_id> - Trigger a scripted world event"
	)


func _players_output() -> String:
	if connected_peers.is_empty():
		return "No players connected."
	var lines: Array[String] = []
	for key in connected_peers:
		var info: Dictionary = connected_peers[key]
		lines.append("[%s] %s in %s" % [str(key), str(info.get("name", "?")), str(info.get("area_id", "?"))])
	return "Connected peers (%d/%d):\n%s" % [connected_peers.size(), max_players, "\n".join(lines)]


func _cmd_kick(parts: Array) -> Dictionary:
	if parts.size() < 2:
		return { "ok": false, "output": "Usage: kick <peer_id> [reason]" }
	var peer_id := int(str(parts[1])) if str(parts[1]).is_valid_int() else -1
	if peer_id == -1 or not connected_peers.has(peer_id):
		return { "ok": false, "output": "Peer %s not found." % (parts[1] if parts.size() > 1 else "?") }
	var reason: String = " ".join(parts.slice(2)) if parts.size() > 2 else "Kicked by server admin"
	unregister_peer(peer_id)
	peer_kicked.emit(peer_id, reason)
	return { "ok": true, "output": "Kicked peer %d (%s)." % [peer_id, reason] }


func _cmd_rules(parts: Array) -> Dictionary:
	if parts.size() < 2:
		var lines: Array[String] = []
		for key in rules:
			lines.append("%s = %s" % [str(key), str(rules[key])])
		return { "ok": true, "output": "Server rules:\n" + "\n".join(lines), "rules": rules.duplicate(true) }
	var key := str(parts[1]).to_lower()
	if not rules.has(key):
		return { "ok": false, "output": "Unknown rule '%s'." % key }
	if parts.size() < 3:
		return { "ok": true, "output": "%s = %s" % [key, str(rules[key])] }
	var value: Variant = _parse_rule_value(" ".join(parts.slice(2)))
	rules[key] = value
	rule_changed.emit(key, value)
	return { "ok": true, "output": "Rule %s set to %s." % [key, str(value)] }


func _parse_rule_value(raw: String) -> Variant:
	var text := raw.strip_edges()
	var lower := text.to_lower()
	if lower == "true" or lower == "false":
		return lower == "true"
	if text.is_valid_int():
		return int(text)
	return text


func _cmd_event(parts: Array) -> Dictionary:
	if parts.size() < 3:
		return { "ok": false, "output": "Usage: event <event_type> <area_id>" }
	var event_type := str(parts[1])
	var area_id := str(parts[2])
	event_requested.emit(event_type, area_id)
	return { "ok": true, "output": "Event '%s' requested for area '%s'." % [event_type, area_id] }


# ------------------------------------------------------------------ status

func get_status_snapshot() -> Dictionary:
	uptime_sec = float(Time.get_ticks_msec() - _clock_start) / 1000.0
	var peers: Array[Dictionary] = []
	for key in connected_peers:
		var info: Dictionary = connected_peers[key]
		peers.append({
			"peer_id": int(key),
			"name": str(info.get("name", "")),
			"area_id": str(info.get("area_id", "")),
		})
	return {
		"server_name": server_name,
		"port": port,
		"max_players": max_players,
		"player_count": connected_peers.size(),
		"uptime_sec": uptime_sec,
		"rules": rules.duplicate(true),
		"peers": peers,
	}


func write_status_json(path: String = 'user://server_status.json') -> bool:
	var snapshot := get_status_snapshot()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(snapshot, "\t"))
	file.close()
	return true
