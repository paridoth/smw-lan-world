extends Node
## M84 — End-of-Session LAN Party Awards Screen.
## Tracks per-player session telemetry and hands out deterministic,
## Mario-Party-style superlative awards plus an overall Party MVP.

## The 8 superlative award categories (deterministic order matters for tests).
const AWARD_CATEGORIES: Array[Dictionary] = [
	{ "id": "coin_baron",     "title": "Coin Baron",           "stat": "coins",             "higher_is_better": true },
	{ "id": "dragon_hunter",  "title": "Dragon Coin Hunter",   "stat": "dragon_coins",      "higher_is_better": true },
	{ "id": "stomp_master",   "title": "Stomp Master",         "stat": "enemies_stomped",   "higher_is_better": true },
	{ "id": "secret_sleuth",  "title": "Secret Sleuth",        "stat": "secret_exits_found", "higher_is_better": true },
	{ "id": "guardian_angel", "title": "Guardian Angel",       "stat": "bubble_rescues",     "higher_is_better": true },
	{ "id": "friendly_menace","title": "Friendly Menace",      "stat": "friendly_bounces",   "higher_is_better": true },
	{ "id": "boss_slayer",    "title": "Boss Slayer",          "stat": "bosses_defeated",    "higher_is_better": true },
	{ "id": "iron_plumber",   "title": "Iron Plumber",         "stat": "deaths",             "higher_is_better": false },
]

## Stats tracked for every registered player.
const TRACKED_STATS: Array[String] = [
	"coins", "dragon_coins", "enemies_stomped", "bosses_defeated",
	"secret_exits_found", "bubble_rescues", "friendly_bounces",
	"deaths", "distance_traveled",
]

## peer_id -> { display_name: String, stats: Dictionary }
var _players: Dictionary = {}


# ==========================================================================
# Telemetry API
# ==========================================================================

func register_player(peer_id: int, display_name: String) -> void:
	var stats: Dictionary = {}
	for stat in TRACKED_STATS:
		stats[stat] = 0
	_players[peer_id] = { "display_name": display_name, "stats": stats }


func record_stat(peer_id: int, stat_key: String, delta: int = 1) -> void:
	if not _players.has(peer_id):
		return
	var entry: Dictionary = _players[peer_id]
	var stats: Dictionary = entry["stats"]
	stats[stat_key] = int(stats.get(stat_key, 0)) + delta


func get_player_stats(peer_id: int) -> Dictionary:
	if not _players.has(peer_id):
		return {}
	return (_players[peer_id] as Dictionary)["stats"]


# ==========================================================================
# Award computation (deterministic)
# ==========================================================================

func compute_awards() -> Dictionary:
	var peer_ids := _sorted_peer_ids()
	var awards: Array[Dictionary] = []
	var wins_by_peer: Dictionary = {}
	var value_by_peer: Dictionary = {}

	for category in AWARD_CATEGORIES:
		var winner_id: int = -1
		var winner_value: int = 0
		for i in peer_ids.size():
			var pid: int = peer_ids[i]
			var value: int = _stat_value(pid, String(category["stat"]))
			if winner_id == -1 or _beats(value, winner_value, bool(category["higher_is_better"]), pid, winner_id):
				winner_id = pid
				winner_value = value
		awards.append({
			"id": category["id"],
			"title": category["title"],
			"winner_peer_id": winner_id,
			"winner_name": _display_name(winner_id),
			"value": winner_value,
		})
		wins_by_peer[winner_id] = int(wins_by_peer.get(winner_id, 0)) + 1

	# --- Overall Party MVP: most superlative wins, tie-break by glory score,
	#     then lowest peer_id (peer_ids iteration keeps the first-best stable).
	var mvp_id: int = -1
	var mvp_wins: int = -1
	var mvp_score: int = -1
	for i in peer_ids.size():
		var pid: int = peer_ids[i]
		var wins: int = int(wins_by_peer.get(pid, 0))
		if wins == 0:
			continue
		var score: int = _mvp_score(pid)
		if wins > mvp_wins or (wins == mvp_wins and score > mvp_score):
			mvp_id = pid
			mvp_wins = wins
			mvp_score = score
	var mvp: Dictionary = {}
	if mvp_id != -1:
		mvp = {
			"peer_id": mvp_id,
			"name": _display_name(mvp_id),
			"award_count": mvp_wins,
			"score": mvp_score,
		}

	# --- Standings sorted by (wins desc, glory score desc, peer_id asc).
	var standings: Array[Dictionary] = []
	for i in peer_ids.size():
		var pid: int = peer_ids[i]
		standings.append({
			"peer_id": pid,
			"name": _display_name(pid),
			"wins": int(wins_by_peer.get(pid, 0)),
			"score": _mvp_score(pid),
			"stats": get_player_stats(pid).duplicate(),
		})
	standings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["wins"] != b["wins"]:
			return int(a["wins"]) > int(b["wins"])
		if a["score"] != b["score"]:
			return int(a["score"]) > int(b["score"])
		return int(a["peer_id"]) < int(b["peer_id"]))

	value_by_peer.clear()
	return { "awards": awards, "mvp": mvp, "standings": standings }


func _sorted_peer_ids() -> Array:
	var ids := _players.keys()
	ids.sort()
	return ids


func _stat_value(peer_id: int, stat_key: String) -> int:
	if not _players.has(peer_id):
		return 0
	return int((_players[peer_id] as Dictionary)["stats"].get(stat_key, 0))


## Glory score used for MVP tie-breaks.
func _mvp_score(peer_id: int) -> int:
	return int(_stat_value(peer_id, "coins")) \
		+ 10 * int(_stat_value(peer_id, "dragon_coins")) \
		+ 25 * int(_stat_value(peer_id, "secret_exits_found"))


## True if `value` should win over `best` given the direction and lowest-peer tie-break.
func _beats(value: int, best: int, higher_is_better: bool, peer_id: int, best_peer_id: int) -> bool:
	if value != best:
		return value > best if higher_is_better else value < best
	return peer_id < best_peer_id


func _display_name(peer_id: int) -> String:
	if not _players.has(peer_id):
		return "Player %d" % peer_id
	return String((_players[peer_id] as Dictionary)["display_name"])


# ==========================================================================
# Programmatic Awards UI
# ==========================================================================

## Builds a crisp programmatic awards PanelContainer. Caller owns the node
## (free it when done); it frees cleanly since it holds no external refs.
func build_awards_ui(summary: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.name = "AwardsScreen"
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)

	# --- MVP banner ---
	var mvp: Dictionary = summary.get("mvp", {})
	var banner := Label.new()
	banner.name = "MVPBanner"
	if not mvp.is_empty():
		banner.text = "★ PARTY MVP: %s — %d awards (score %d) ★" % [
			String(mvp.get("name", "?")), int(mvp.get("award_count", 0)), int(mvp.get("score", 0))]
	else:
		banner.text = "★ PARTY MVP: Nobody took the crown this session ★"
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(banner)

	# --- One row per award category ---
	var awards: Array = summary.get("awards", [])
	for i in awards.size():
		var entry: Dictionary = awards[i]
		var row := HBoxContainer.new()
		row.name = "AwardRow_%d" % i
		var title := Label.new()
		title.text = "%s:" % String(entry.get("title", "?"))
		row.add_child(title)
		var winner := Label.new()
		winner.text = "%s (%d)" % [String(entry.get("winner_name", "?")), int(entry.get("value", 0))]
		row.add_child(winner)
		root.add_child(row)

	return panel