extends Node
class_name PartyModeCrownTag

## M81 — Party Mode: Free-Roam Tag / Super Crown Keep-Away.
## Host-authoritative LAN party mode layered over any free-roam stage:
##   - One player holds the Super Crown and earns hold_time_sec every tick.
##   - Touching another player (try_steal_crown) transfers the Crown with a
##     short tag-back immunity cooldown (STEAL_COOLDOWN_SEC) so players
##     don't ping-pong the Crown instantaneously.
##   - Dying drops the Crown at the player's last safe spot; anyone can pick
##     it up once dropped.
##   - First player to reach target_hold_sec wins; otherwise the highest
##     hold_time_sec when match_duration_sec expires wins (tie-break by
##     peer_id ascending).

# --- Match tuning constants ---------------------------------------------
const DEFAULT_MATCH_DURATION: float = 120.0
const DEFAULT_TARGET_HOLD: float = 45.0
const STEAL_COOLDOWN_SEC: float = 1.0

signal crown_match_started(config: Dictionary)
signal crown_holder_changed(new_holder_id: int, old_holder_id: int, reason: String)
signal crown_dropped(world_pos: Vector2, previous_holder_id: int)
signal crown_match_finished(results: Dictionary)

# --- Match state ----------------------------------------------------------
var active: bool = false
## Peer id currently holding the Super Crown; -1 when dropped/unheld.
var holder_peer_id: int = -1
## World position where the Crown was last dropped (pickup target).
var dropped_pos: Vector2 = Vector2.ZERO
## peer_id -> accumulated hold_time_sec.
var hold_times: Dictionary = {}
## Tag-back immunity timer; steals rejected while > 0.0.
var steal_cooldown: float = 0.0
## Countdown until match expiry (time-out winner = highest hold time).
var remaining_sec: float = 0.0
## Win condition: holder reaching this accumulated hold time wins early.
var target_hold_sec: float = 0.0


# ==========================================================================
# Match lifecycle
# ==========================================================================

func start_match(peer_ids: Array[int], initial_holder_id: int = -1, duration_sec: float = DEFAULT_MATCH_DURATION, target_hold: float = DEFAULT_TARGET_HOLD) -> void:
	active = true
	holder_peer_id = initial_holder_id
	dropped_pos = Vector2.ZERO
	hold_times.clear()
	for peer_id in peer_ids:
		hold_times[peer_id] = 0.0
	steal_cooldown = 0.0
	remaining_sec = duration_sec
	target_hold_sec = target_hold
	crown_match_started.emit({
		"peer_ids": peer_ids,
		"initial_holder_id": initial_holder_id,
		"duration_sec": duration_sec,
		"target_hold_sec": target_hold,
	})


func _finish_match(reason: String) -> void:
	active = false
	var standings := get_standings()
	var winner_id: int = -1
	if not standings.is_empty():
		winner_id = int(standings[0]["peer_id"])
	crown_match_finished.emit({
		"winner_id": winner_id,
		"reason": reason,
		"standings": standings,
	})


# ==========================================================================
# Crown transfer
# ==========================================================================

## Attacker touches defender (current holder): transfers the Crown if the
## tag-back immunity cooldown has expired. Returns true on success.
func try_steal_crown(attacker_id: int, defender_id: int) -> bool:
	if not active:
		return false
	if defender_id != holder_peer_id or holder_peer_id == -1:
		return false
	if attacker_id == defender_id:
		return false
	if steal_cooldown > 0.0:
		return false
	var old_holder := holder_peer_id
	holder_peer_id = attacker_id
	steal_cooldown = STEAL_COOLDOWN_SEC
	crown_holder_changed.emit(attacker_id, old_holder, "steal")
	return true


## Holder dies: Crown drops at their last safe spot for anyone to grab.
func drop_crown(world_pos: Vector2) -> void:
	if not active:
		return
	var previous := holder_peer_id
	holder_peer_id = -1
	dropped_pos = world_pos
	crown_dropped.emit(world_pos, previous)


## Pick up a dropped Crown. Succeeds only while the Crown is unheld.
func pickup_dropped_crown(peer_id: int) -> bool:
	if not active or holder_peer_id != -1:
		return false
	var old_holder := holder_peer_id
	holder_peer_id = peer_id
	crown_holder_changed.emit(peer_id, old_holder, "pickup")
	return true


# ==========================================================================
# Simulation tick & standings
# ==========================================================================

func tick(delta: float) -> void:
	if not active:
		return
	if steal_cooldown > 0.0:
		steal_cooldown = maxf(0.0, steal_cooldown - delta)
	remaining_sec = maxf(0.0, remaining_sec - delta)
	if holder_peer_id != -1:
		var t: float = hold_times.get(holder_peer_id, 0.0)
		hold_times[holder_peer_id] = t + delta
		if target_hold_sec > 0.0 and t + delta >= target_hold_sec:
			_finish_match("target_hold_reached")
			return
	if remaining_sec <= 0.0:
		_finish_match("time_expired")


## Standings sorted descending by hold_time, tie-break peer_id ascending.
func get_standings() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for key in hold_times:
		rows.append({
			"peer_id": int(key),
			"hold_time": float(hold_times[key]),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var at := float(a["hold_time"])
		var bt := float(b["hold_time"])
		if at != bt:
			return at > bt
		return int(a["peer_id"]) < int(b["peer_id"])
	)
	return rows