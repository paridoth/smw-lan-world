extends Node

## M79 — Live World Events: Golden Coin Rush & Star Meteor.
## Host-authoritative, deterministic LAN event hub that pulls free-roaming
## players together:
##   - "golden_coin_rush": 2x coin value + golden coin spawn waves in an area.
##   - "star_meteor": falling star crater granting Starman + bonus coins to finder.
## Supports timer expiry, deterministic seeding, and late-join snapshots.

# --- Event type constants ----------------------------------------------
const EVENT_GOLDEN_COIN_RUSH := "golden_coin_rush"
const EVENT_STAR_METEOR := "star_meteor"
const DEFAULT_DURATION_SEC := 30.0

const _VALID_EVENT_TYPES: Array[String] = [EVENT_GOLDEN_COIN_RUSH, EVENT_STAR_METEOR]

signal world_event_started(event: Dictionary)
signal world_event_updated(event: Dictionary)
signal world_event_ended(event: Dictionary, reason: String)

## Active event (empty Dictionary while idle).
var active_event: Dictionary = {}
## Completed/expired events for the session.
var event_history: Array[Dictionary] = []


# ==========================================================================
# Event lifecycle
# ==========================================================================

## Start a host-authoritative world event in `area_id`. Deterministic seeding:
## when seed_val == 0, falls back to area_id's hash so replays are reproducible.
func start_event(event_type: String, area_id: String, duration_sec: float = DEFAULT_DURATION_SEC, seed_val: int = 0) -> Dictionary:
	if event_type not in _VALID_EVENT_TYPES:
		return {}
	if active_event.has("id"):
		_end_active_event("replaced")

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val if seed_val != 0 else absi(area_id.hash())
	# Deterministic meteor crater position within the area's tile region.
	var meteor_pos := Vector2(rng.randf_range(256.0, 8192.0), rng.randf_range(64.0, 900.0))

	var event := {
		"id": "%s_%d" % [event_type, rng.randi_range(1, 999999)],
		"type": event_type,
		"area_id": area_id,
		"duration_sec": maxf(duration_sec, 0.0),
		"remaining_sec": maxf(duration_sec, 0.0),
		"coin_multiplier": 2 if event_type == EVENT_GOLDEN_COIN_RUSH else 1,
		"meteor_pos": meteor_pos,
		"claimed_by_peer": -1,
		"active": true,
	}
	active_event = event
	world_event_started.emit(active_event)
	return active_event


## Advance the active event timer. Call once per frame with real delta.
func tick(delta: float) -> void:
	if not active_event.has("id"):
		return
	active_event["remaining_sec"] = float(active_event["remaining_sec"]) - delta
	if float(active_event["remaining_sec"]) <= 0.0:
		_end_active_event("timeout")
	else:
		world_event_updated.emit(active_event)


## Coin value multiplier for pickups inside `area_id` (2 during an active
## golden_coin_rush there, otherwise 1).
func get_coin_multiplier_for_area(area_id: String) -> int:
	if not active_event.has("id"):
		return 1
	if String(active_event["type"]) == EVENT_GOLDEN_COIN_RUSH and String(active_event["area_id"]) == area_id:
		return int(active_event["coin_multiplier"])
	return 1


## First peer to touch the falling star's crater claims it. Ends the event
## with reason "claimed" and returns { starman, bonus_coins, peer_id };
## otherwise returns { claimed: false }.
func claim_star_meteor(peer_id: int) -> Dictionary:
	if not active_event.has("id"):
		return {"claimed": false}
	if String(active_event["type"]) != EVENT_STAR_METEOR or int(active_event["claimed_by_peer"]) != -1:
		return {"claimed": false}
	active_event["claimed_by_peer"] = peer_id
	var reward := {
		"starman": true,
		"bonus_coins": 25,
		"peer_id": peer_id,
	}
	_end_active_event("claimed")
	return reward


# ==========================================================================
# Late-join snapshots
# ==========================================================================

## Full state snapshot for late-joining LAN clients.
func get_snapshot() -> Dictionary:
	var history_copy: Array[Dictionary] = []
	for entry in event_history:
		history_copy.append(entry.duplicate(true))
	return {
		"active_event": active_event.duplicate(true),
		"event_history": history_copy,
	}


## Restore state from a host snapshot (client-side apply on join).
func apply_snapshot(snap: Dictionary) -> void:
	var incoming_active: Dictionary = snap.get("active_event", {})
	active_event = incoming_active.duplicate(true) if not incoming_active.is_empty() else {}
	event_history.clear()
	var incoming_history: Array = snap.get("event_history", [])
	for entry in incoming_history:
		if entry is Dictionary:
			event_history.append(entry.duplicate(true))


# ==========================================================================
# Internals
# ==========================================================================

func _end_active_event(reason: String) -> void:
	if not active_event.has("id"):
		return
	var ended := active_event.duplicate(true)
	ended["active"] = false
	ended["end_reason"] = reason
	event_history.append(ended)
	active_event = {}
	world_event_ended.emit(ended, reason)