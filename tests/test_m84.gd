extends SceneTree

## M84 — End-of-Session LAN Party Awards Screen. Verifies:
##   - 4 registered players with distinct stat profiles all track correctly
##   - compute_awards() returns all 8 superlatives with exact expected winners
##     (Iron Plumber picks Luigi with lowest deaths == 0) and Mario as MVP
##   - build_awards_ui() returns a Control containing the MVP banner text +
##     all 8 award titles, and frees cleanly

const AwardsScreenScript := preload("res://scripts/party/party_awards_screen.gd")

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

# Frame-2 runner: let autoloads settle before exercising the awards screen.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M84")
			quit(0)
		else:
			push_error("M84 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	var screen: Node = AwardsScreenScript.new()
	root.add_child(screen)

	# --- Register roster & feed distinct stat profiles ---
	screen.register_player(1, "Mario")
	screen.register_player(2, "Luigi")
	screen.register_player(3, "Toad")
	screen.register_player(4, "Yoshi")

	for i in 30:
		screen.record_stat(1, "coins")          # Mario: max coins
	for i in 5:
		screen.record_stat(1, "dragon_coins")   # Mario: max dragon coins
	for i in 3:
		screen.record_stat(1, "secret_exits_found")  # Mario: max secret exits
	screen.record_stat(1, "deaths", 5)
	screen.record_stat(1, "enemies_stomped", 8)
	screen.record_stat(1, "distance_traveled", 900)

	for i in 25:
		screen.record_stat(2, "coins")
	screen.record_stat(2, "bubble_rescues", 4)  # Luigi: max rescues
	# Luigi deaths stays 0 (Iron Plumber!)
	screen.record_stat(2, "friendly_bounces", 3)

	for i in 12:
		screen.record_stat(3, "coins")
	screen.record_stat(3, "enemies_stomped", 20)  # Toad: max stomps
	screen.record_stat(3, "bosses_defeated", 2)   # Toad: boss slayer
	screen.record_stat(3, "deaths", 3)

	for i in 8:
		screen.record_stat(4, "coins")
	screen.record_stat(4, "friendly_bounces", 7)  # Yoshi: max bounces
	screen.record_stat(4, "bubble_rescues", 1)
	screen.record_stat(4, "deaths", 4)

	# --- Telemetry checks ---
	if screen.get_player_stats(1).get("coins", -1) != 30:
		_fail("Mario coin telemetry wrong")
	if screen.get_player_stats(2).get("deaths", -1) != 0:
		_fail("Luigi should have 0 deaths")

	# --- Award computation checks ---
	var summary: Dictionary = screen.compute_awards()
	var awards: Array = summary.get("awards", [])
	if awards.size() != 8:
		_fail("expected 8 award categories, got %d" % awards.size())

	var expected_winners := {
		"coin_baron": 1,        # Mario — 30 coins
		"dragon_hunter": 1,     # Mario — 5 dragon coins
		"stomp_master": 3,      # Toad — 20 stomps
		"secret_sleuth": 1,     # Mario — 3 secret exits
		"guardian_angel": 2,    # Luigi — 4 rescues
		"friendly_menace": 4,   # Yoshi — 7 bounces
		"boss_slayer": 3,       # Toad — 2 bosses
		"iron_plumber": 2,      # Luigi — 0 deaths
	}
	for i in awards.size():
		var entry: Dictionary = awards[i]
		var expected_id: int = expected_winners.get(String(entry["id"]), -99)
		if int(entry["winner_peer_id"]) != expected_id:
			_fail("award %s won by peer %d, expected %d" % [entry["id"], entry["winner_peer_id"], expected_id])

	var mvp: Dictionary = summary.get("mvp", {})
	if int(mvp.get("peer_id", -1)) != 1 or String(mvp.get("name", "")) != "Mario":
		_fail("expected Mario as Party MVP, got %s" % str(mvp))
	if int(mvp.get("award_count", 0)) != 3:
		_fail("Mario should hold 3 superlatives, got %d" % int(mvp.get("award_count", -1)))

	var standings: Array = summary.get("standings", [])
	if standings.size() != 4:
		_fail("expected 4 standings rows")
	elif int(standings[0].get("peer_id", -1)) != 1:
		_fail("Mario should top the standings")

	# --- UI checks ---
	var ui: Control = screen.build_awards_ui(summary)
	if ui == null or not (ui is PanelContainer):
		_fail("build_awards_ui returned no Control")
	else:
		var texts := _collect_label_texts(ui)
		var joined := "\n".join(texts)
		if not joined.contains("PARTY MVP: Mario"):
			_fail("UI missing MVP banner text:\n%s" % joined)
		for i in awards.size():
			if not joined.contains(String(awards[i]["title"])):
				_fail("UI missing award title: %s" % awards[i]["title"])
		ui.free()
		if is_instance_valid(ui):
			_fail("awards UI did not free cleanly")

	screen.free()
	return false


func _collect_label_texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	if node is Label:
		out.append((node as Label).text)
	for child in node.get_children():
		out.append_array(_collect_label_texts(child))
	return out


func _fail(msg: String) -> void:
	push_error("M84: " + msg)
	_ok = false