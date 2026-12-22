extends SceneTree

## M79 — Live World Events: Golden Coin Rush & Star Meteor. Verifies:
##   - Golden Coin Rush doubles coin multiplier in its area only, timeout ends it
##   - Star Meteor claim grants Starman + bonus coins, second claim fails cleanly
##   - get_snapshot()/apply_snapshot() late-join sync between manager instances

const WorldEventManagerScript := preload("res://scripts/party/world_event_manager.gd")

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("M79 FAIL: " + msg)
		_ok = false


func _initialize() -> void:
	pass


# Frame-2 runner: let autoloads settle before exercising the manager.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M79")
			quit(0)
		else:
			push_error("M79 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true
	_run_tests()
	return false


func _run_tests() -> void:
	var host := WorldEventManagerScript.new()
	root.add_child(host)

	# --- Golden Coin Rush ---
	var started_seen := [false]
	host.world_event_started.connect(func(_e: Dictionary) -> void: started_seen[0] = true)
	var ended_events: Array = []
	host.world_event_ended.connect(func(e: Dictionary, reason: String) -> void: ended_events.append([e, reason]))

	var ev := host.start_event(WorldEventManagerScript.EVENT_GOLDEN_COIN_RUSH, "w1_1_meadow_1")
	_check(not ev.is_empty(), "coin rush start returned empty dict")
	_check(started_seen[0], "world_event_started not emitted")
	_check(host.get_coin_multiplier_for_area("w1_1_meadow_1") == 2, "coin rush multiplier != 2 in target area")
	_check(host.get_coin_multiplier_for_area("w2_1_donut_1") == 1, "multiplier leaked into other area")
	_check(absf(float(ev.get("remaining_sec", 0.0)) - 30.0) < 0.001, "unexpected default duration")

	host.tick(31.0)
	_check(host.active_event.is_empty(), "event did not end after tick(31.0)")
	_check(host.get_coin_multiplier_for_area("w1_1_meadow_1") == 1, "multiplier not restored after timeout")
	_check(ended_events.size() == 1 and String(ended_events[0][1]) == "timeout", "expected one 'timeout' end event")
	_check(host.event_history.size() == 1, "event_history missing timed-out entry")

	# --- Star Meteor ---
	started_seen[0] = false
	var meteor := host.start_event(WorldEventManagerScript.EVENT_STAR_METEOR, "w2_1_donut_1", 30.0, 42)
	_check(not meteor.is_empty(), "star meteor start returned empty dict")
	_check(meteor.get("meteor_pos") is Vector2, "meteor_pos missing/invalid")

	var reward: Dictionary = host.claim_star_meteor(3)
	_check(bool(reward.get("starman", false)), "claim did not grant starman")
	_check(int(reward.get("bonus_coins", 0)) == 25, "claim did not grant 25 bonus coins")
	_check(int(reward.get("peer_id", -1)) == 3, "claim reward wrong peer_id")
	_check(host.active_event.is_empty(), "meteor event did not end after claim")
	_check(ended_events.size() == 2 and String(ended_events[1][1]) == "claimed", "expected 'claimed' end event")

	var second: Dictionary = host.claim_star_meteor(7)
	_check(bool(second.get("claimed", true)) == false, "second claim should fail cleanly")
	_check(host.event_history.size() == 2, "history should contain exactly 2 ended events")

	# --- Late-join snapshot sync ---
	var rush := host.start_event(WorldEventManagerScript.EVENT_GOLDEN_COIN_RUSH, "w1_1_meadow_1")
	_check(not rush.is_empty(), "second coin rush failed to start")
	host.tick(5.0)

	var client := WorldEventManagerScript.new()
	root.add_child(client)
	client.apply_snapshot(host.get_snapshot())
	_check(not client.active_event.is_empty(), "client missing active event after apply_snapshot")
	_check(String(client.active_event.get("id", "")) == String(rush.get("id", "")), "snapshot event id mismatch")
	_check(absf(float(client.active_event.get("remaining_sec", 0.0)) - float(rush.get("remaining_sec", 0.0))) < 0.001, "snapshot remaining_sec mismatch")
	_check(client.get_coin_multiplier_for_area("w1_1_meadow_1") == 2, "client multiplier wrong after late-join sync")

	host.queue_free()
	client.queue_free()