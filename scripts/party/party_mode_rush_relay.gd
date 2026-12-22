extends Node

## M80 — Party Mode: Timed Coin Rush & Speedrun Relay.
## Host-authoritative competitive/co-op LAN party modes layered over the
## campaign stages:
##   - "coin_rush":       N players race a countdown timer collecting coins;
##                        dragon coins are worth 10 pts, deaths deduct a
##                        configurable penalty fraction; highest score at
##                        timer expiry wins (tie-break by peer_id ascending).
##   - "speedrun_relay":  teams clear a sequence of target stages; clearing
##                        leg K hands the baton to the next runner/leg with
##                        per-leg split times, culminating in total relay time
##                        & gold/silver/bronze medal tier vs. par time.

# --- Mode constants ------------------------------------------------------
const MODE_NONE := "none"
const MODE_COIN_RUSH := "coin_rush"
const MODE_SPEEDRUN_RELAY := "speedrun_relay"

# Scoring / relay tuning ---------------------------------------------
const DRAGON_COIN_POINTS := 10
const DEFAULT_RUSH_DURATION_SEC := 90.0
const DEFAULT_DEATH_PENALTY_RATIO := 0.2
const DEFAULT_RELAY_GOLD_PAR_SEC := 120.0
## Medal tier thresholds relative to gold par time.
const SILVER_MULT := 1.25
const BRONZE_MULT := 1.5

signal match_started(mode: String, config: Dictionary)
signal score_updated(peer_id: int, score: int)
signal relay_leg_completed(leg_index: int, stage_id: String, peer_id: int, split_sec: float)
signal match_finished(mode: String, results: Dictionary)

# --- Coin Rush state ------------------------------------------------------
var _rush_active: bool = false
var _rush_duration_sec: float = 0.0
var _rush_remaining_sec: float = 0.0
var _death_penalty_ratio: float = DEFAULT_DEATH_PENALTY_RATIO
## peer_id -> accumulated score.
var _scores: Dictionary = {}

# --- Speedrun Relay state -------------------------------------------------
var _relay_active: bool = false
var _relay_stage_sequence: Array[String] = []
var _relay_leg_index: int = 0
var _relay_splits: Array[float] = []
var _relay_elapsed_sec: float = 0.0
## peer_id -> runner assigned to the current leg (for team rotation support).
var _relay_runner_by_peer: Dictionary = {}
var _relay_medal: String = ""
var _relay_gold_par_sec: float = DEFAULT_RELAY_GOLD_PAR_SEC

# --- Match results --------------------------------------------------------
var _last_results: Dictionary = {}


# ==========================================================================
# Coin Rush
# ==========================================================================

## Begin a timed coin rush for `peer_ids`. Host-authoritative: the countdown
## only advances via tick(delta) called by the host.
func start_coin_rush(peer_ids: Array[int], duration_sec: float = DEFAULT_RUSH_DURATION_SEC, death_penalty_ratio: float = DEFAULT_DEATH_PENALTY_RATIO) -> void:
	_scores.clear()
	for pid in peer_ids:
		_scores[pid] = 0
	_rush_duration_sec = maxf(duration_sec, 0.0)
	_rush_remaining_sec = _rush_duration_sec
	_death_penalty_ratio = clampf(death_penalty_ratio, 0.0, 1.0)
	_rush_active = true
	match_started.emit(MODE_COIN_RUSH, {
		"mode": MODE_COIN_RUSH,
		"peer_ids": peer_ids.duplicate(),
		"duration_sec": _rush_duration_sec,
		"death_penalty_ratio": _death_penalty_ratio,
	})


## Register a coin pickup for `peer_id`. Dragon coins are worth 10 pts,
## regular coins 1 pt each. Returns the player's new score.
func record_coin_pickup(peer_id: int, amount: int = 1, is_dragon_coin: bool = false) -> int:
	if not _rush_active:
		return int(_scores.get(peer_id, 0))
	var gained: int = maxi(amount, 0) * (DRAGON_COIN_POINTS if is_dragon_coin else 1)
	var new_score: int = int(_scores.get(peer_id, 0)) + gained
	_scores[peer_id] = new_score
	score_updated.emit(peer_id, new_score)
	return new_score


## Death penalty: deducts int(floor(score * death_penalty_ratio)), never
## below 0. Returns the player's new score.
func record_player_death(peer_id: int) -> int:
	if not _rush_active:
		return int(_scores.get(peer_id, 0))
	var current: int = int(_scores.get(peer_id, 0))
	var penalty: int = int(floor(float(current) * _death_penalty_ratio))
	var new_score: int = maxi(current - penalty, 0)
	_scores[peer_id] = new_score
	score_updated.emit(peer_id, new_score)
	return new_score


## Host-driven master clock: advances the coin rush countdown (finishing the
## match at <= 0) and the relay's elapsed time in a single call.
func tick(delta: float) -> void:
	if _relay_active:
		_relay_elapsed_sec += delta
	if _rush_active:
		_rush_remaining_sec -= delta
		if _rush_remaining_sec <= 0.0:
			_rush_remaining_sec = 0.0
			_finish_coin_rush()


## Leaderboard sorted descending by score, tie-break by peer_id ascending.
func get_leaderboard() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for key in _scores:
		rows.append({"peer_id": int(key), "score": int(_scores[key])})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a["score"])
		var sb: int = int(b["score"])
		if sa != sb:
			return sa > sb
		return int(a["peer_id"]) < int(b["peer_id"])
	)
	return rows


func _finish_coin_rush() -> void:
	_rush_active = false
	var leaderboard := get_leaderboard()
	var winner_peer: int = -1
	if leaderboard.size() > 0:
		winner_peer = int(leaderboard[0]["peer_id"])
	_last_results = {
		"mode": MODE_COIN_RUSH,
		"leaderboard": leaderboard,
		"winner_peer_id": winner_peer,
		"duration_sec": _rush_duration_sec,
	}
	match_finished.emit(MODE_COIN_RUSH, _last_results)


# ==========================================================================
# Speedrun Relay
# ==========================================================================

## Begin a speedrun relay across `stage_sequence`. Teams clear leg K, then the
## baton passes to the next runner for leg K+1. Splits are recorded per leg;
## the total time determines gold/silver/bronze vs. `gold_par_sec`.
func start_speedrun_relay(stage_sequence: Array[String], peer_ids: Array[int], gold_par_sec: float = DEFAULT_RELAY_GOLD_PAR_SEC) -> void:
	_relay_stage_sequence.clear()
	for stage in stage_sequence:
		_relay_stage_sequence.append(stage)
	_relay_runner_by_peer.clear()
	var idx: int = 0
	for pid in peer_ids:
		_relay_runner_by_peer[pid] = idx
		idx += 1
	if idx == 0:
		idx = 1
	_relay_leg_index = 0
	_relay_splits.clear()
	_relay_elapsed_sec = 0.0
	_relay_medal = ""
	_relay_gold_par_sec = gold_par_sec
	_relay_active = _relay_stage_sequence.size() > 0
	match_started.emit(MODE_SPEEDRUN_RELAY, {
		"mode": MODE_SPEEDRUN_RELAY,
		"stage_sequence": _relay_stage_sequence.duplicate(),
		"peer_ids": peer_ids.duplicate(),
		"gold_par_sec": gold_par_sec,
	})


## The current expected stage id for leg K, or "" when idle/finished.
func _expected_stage() -> String:
	if not _relay_active or _relay_leg_index >= _relay_stage_sequence.size():
		return ""
	return _relay_stage_sequence[_relay_leg_index]


## Attempt to clear the current leg on `stage_id`. Validates against the
## expected stage, records the split time, and advances the baton. Returns
## true when the leg was accepted. On final-leg completion the relay finishes
## with total_time_sec and a medal tier.
func complete_current_leg(stage_id: String, peer_id: int) -> bool:
	if not _relay_active:
		return false
	var expected: String = _expected_stage()
	if stage_id != expected:
		return false
	var leg_completed: int = _relay_leg_index
	_relay_splits.append(_relay_elapsed_sec)
	relay_leg_completed.emit(leg_completed, stage_id, peer_id, _relay_elapsed_sec)
	_relay_leg_index += 1
	if _relay_leg_index >= _relay_stage_sequence.size():
		_finish_relay()
	return true


func _finish_relay() -> void:
	_relay_active = false
	var total_time: float = _relay_elapsed_sec
	_relay_medal = _medal_for(total_time)
	_last_results = {
		"mode": MODE_SPEEDRUN_RELAY,
		"splits": _relay_splits.duplicate(),
		"total_time_sec": total_time,
		"medal": _relay_medal,
	}
	match_finished.emit(MODE_SPEEDRUN_RELAY, _last_results)


## Snapshot of relay state for HUDs and late-join sync.
func get_relay_status() -> Dictionary:
	return {
		"active": _relay_active,
		"current_leg": _relay_leg_index,
		"total_legs": _relay_stage_sequence.size(),
		"splits": _relay_splits.duplicate(),
		"elapsed_sec": _relay_elapsed_sec,
		"medal": _relay_medal,
	}


func _medal_for(total_time: float) -> String:
	var par := _relay_gold_par_sec
	if total_time <= par:
		return "gold"
	if total_time <= par * SILVER_MULT:
		return "silver"
	if total_time <= par * BRONZE_MULT:
		return "bronze"
	return ""