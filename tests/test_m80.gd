extends SceneTree

## M80 — Party Mode: Timed Coin Rush & Speedrun Relay. Verifies:
##   - Coin Rush: coins + dragon coin (+10), death penalty, timer expiry
##     finishes the match with a sorted leaderboard and match_finished signal.
##   - Speedrun Relay: per-leg splits with wrong-stage rejection, total time,
##     gold medal under par, and match_finished signal.

const PartyModeScript := preload("res://scripts/party/party_mode_rush_relay.gd")

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("M80 FAIL: " + msg)
		_ok = false


func _initialize() -> void:
	pass


# Frame-2 runner: let autoloads settle before exercising the mode node.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M80")
			quit(0)
		else:
			push_error("M80 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true
	_run_tests()
	return false


func _run_tests() -> void:
	var mgr := PartyModeScript.new()
	root.add_child(mgr)

	_test_coin_rush(mgr)
	_test_speedrun_relay(mgr)

	mgr.free()


# ==========================================================================
# Coin Rush
# ==========================================================================

func _test_coin_rush(mgr: Node) -> void:
	var finished := {"fired": false, "mode": "", "results": {}}
	var on_finished := func(mode: String, results: Dictionary) -> void:
		finished["fired"] = true
		finished["mode"] = mode
		finished["results"] = results
	mgr.match_finished.connect(on_finished)

	var rush_peers: Array[int] = [1, 2, 3]
	mgr.start_coin_rush(rush_peers, 90.0, 0.2)
	_check(mgr._rush_active, "coin rush should be active after start")

	# P1: 5 coins + 1 dragon coin = 5 + 10 = 15 pts.
	var s1: int = mgr.record_coin_pickup(1, 5, false)
	_check(s1 == 5, "P1 should have 5 pts after 5 coins, got %d" % s1)
	s1 = mgr.record_coin_pickup(1, 1, true)
	_check(s1 == 15, "dragon coin should award +10 pts; P1 expected 15, got %d" % s1)

	# P2: 8 coins then a death -> 8 - floor(8 * 0.2) = 7 pts.
	mgr.record_coin_pickup(2, 8, false)
	var s2: int = mgr.record_player_death(2)
	_check(s2 == 7, "P2 death penalty expected 7 pts, got %d" % s2)

	# P3: idle at 0; death on 0 stays at 0.
	mgr.record_player_death(3)
	_check(int(mgr._scores[3]) == 0, "P3 score should stay 0 after death")

	# Leaderboard: P1 (15) > P2 (7) > P3 (0).
	var board: Array[Dictionary] = mgr.get_leaderboard()
	_check(board.size() == 3, "leaderboard should have 3 rows")
	_check(int(board[0]["peer_id"]) == 1 and int(board[0]["score"]) == 15, "P1 should lead with 15")
	_check(int(board[1]["peer_id"]) == 2 and int(board[1]["score"]) == 7, "P2 should be second with 7")
	_check(int(board[2]["peer_id"]) == 3, "P3 should be last")

	# Tie-break: equal scores sorted by peer_id ascending.
	mgr._scores[2] = 15
	var tie_board: Array[Dictionary] = mgr.get_leaderboard()
	_check(int(tie_board[0]["peer_id"]) == 1 and int(tie_board[1]["peer_id"]) == 2,
		"tie-break should order peer 1 before peer 2 at equal scores")

	# Tick past the 90s timer -> match finishes.
	mgr.tick(91.0)
	_check(finished["fired"], "match_finished should fire on timer expiry")
	_check(str(finished["mode"]) == PartyModeScript.MODE_COIN_RUSH, "match_finished mode should be coin_rush")
	var results: Dictionary = finished["results"]
	_check(int(results.get("winner_peer_id", -1)) == 1, "P1 should be the winner")
	_check(not mgr._rush_active, "rush should be inactive after expiry")


# ==========================================================================
# Speedrun Relay
# ==========================================================================

func _test_speedrun_relay(mgr: Node) -> void:
	var finished := {"fired": false, "mode": "", "results": {}}
	var on_finished := func(mode: String, results: Dictionary) -> void:
		finished["fired"] = true
		finished["mode"] = mode
		finished["results"] = results
	mgr.match_finished.connect(on_finished)

	var stages: Array[String] = ["w1_1_meadow_1", "w1_2_hillside_slide", "w1_3_yoshi_grove"]
	var relay_peers: Array[int] = [1, 2, 3]
	mgr.start_speedrun_relay(stages, relay_peers, 120.0)

	var status: Dictionary = mgr.get_relay_status()
	_check(bool(status["active"]), "relay should be active after start")
	_check(int(status["total_legs"]) == 3, "relay should have 3 legs")
	_check(int(status["current_leg"]) == 0, "relay should start at leg 0")

	# Wrong stage id is rejected.
	_check(not mgr.complete_current_leg("w9_9_wrong_stage", 1), "wrong stage_id should be rejected")
	_check(int(mgr.get_relay_status()["current_leg"]) == 0, "leg index unchanged after rejection")

	# Leg 1: tick 30s then clear.
	mgr.tick(30.0)
	_check(mgr.complete_current_leg("w1_1_meadow_1", 1), "leg 0 should complete on correct stage")
	var splits: Array = mgr.get_relay_status()["splits"]
	_check(splits.size() == 1 and absf(float(splits[0]) - 30.0) < 0.001,
		"split 0 should be ~30s, got %s" % str(splits))

	# Leg 2: tick 40s then clear (elapsed 70 total).
	mgr.tick(40.0)
	_check(mgr.complete_current_leg("w1_2_hillside_slide", 2), "leg 1 should complete on correct stage")

	# Leg 3: tick 20s then clear (total 90 < 120 par => gold).
	mgr.tick(20.0)
	_check(mgr.complete_current_leg("w1_3_yoshi_grove", 3), "final leg should complete")

	status = mgr.get_relay_status()
	splits = status["splits"]
	_check(splits.size() == 3, "relay should record 3 splits, got %d" % splits.size())
	_check(int(status["current_leg"]) == 3, "final leg index should be 3 after all legs complete")
	_check(str(status["medal"]) == "gold", "relay status should report gold medal, got %s" % str(status["medal"]))

	var results: Dictionary = finished["results"]
	_check(finished["fired"], "match_finished should fire after final leg")
	_check(str(finished["mode"]) == PartyModeScript.MODE_SPEEDRUN_RELAY, "match_finished mode should be speedrun_relay")
	var total := float(results.get("total_time_sec", -1.0))
	_check(absf(total - 90.0) < 0.001, "total relay time should be 90s, got %f" % total)
	_check(str(results.get("medal", "")) == "gold", "medal under par should be gold, got %s" % str(results.get("medal")))

	# Further leg completion after finish is rejected.
	_check(not mgr.complete_current_leg("w1_3_yoshi_grove", 3), "no legs should complete after relay finished")