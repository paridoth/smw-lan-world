extends SceneTree

## M81 — Party Mode: Free-Roam Tag / Super Crown Keep-Away. Verifies:
##   - start_match initializes holder + hold timers for all peers
##   - tick() accrues hold_time for the current Crown holder
##   - try_steal_crown transfers the Crown, then tag-back cooldown blocks
##     an instant steal-back until it expires (STEAL_COOLDOWN_SEC == 1.0)
##   - drop_crown -> holder == -1 -> pickup restores holding
##   - hold_times reaching target_hold_sec finishes the match with the
##     holder as winner and emits crown_match_finished

const PartyModeCrownTagScript := preload("res://scripts/party/party_mode_crown_tag.gd")

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true
var _match_done: bool = false
var _final_results: Dictionary = {}

func _initialize() -> void:
	pass

# Frame-2 runner: let autoloads settle before exercising the party mode.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M81")
			quit(0)
		else:
			push_error("M81 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	var game := PartyModeCrownTagScript.new()
	root.add_child(game)
	game.crown_match_finished.connect(_on_crown_match_finished)

	# --- Match start: peers 1..3, peer 1 starts with the Crown ------------
	game.start_match([1, 2, 3], 1, 120.0, 20.0)
	_check(game.active, "match should be active after start_match")
	_check(game.holder_peer_id == 1, "initial holder should be peer 1")
	_check(float(game.hold_times.get(2, -1.0)) == 0.0, "peer 2 starts at 0 hold time")

	# --- Holder accrues hold time ----------------------------------------
	game.tick(5.0)
	_check(absf(float(game.hold_times[1]) - 5.0) < 0.0001, "peer 1 should accrue 5.0s hold time")

	# --- Peer 2 steals the Crown ------------------------------------------
	_check(game.try_steal_crown(2, 1), "peer 2 steal should succeed (cooldown expired)")
	_check(game.holder_peer_id == 2, "holder should be peer 2 after steal")
	_check(absf(game.steal_cooldown - PartyModeCrownTagScript.STEAL_COOLDOWN_SEC) < 0.0001,
		"steal should set tag-back cooldown to STEAL_COOLDOWN_SEC")

	# --- Instant steal-back rejected during cooldown -----------------------
	_check(not game.try_steal_crown(1, 2), "peer 1 steal-back must be blocked during cooldown")
	_check(game.holder_peer_id == 2, "holder must remain peer 2 while on cooldown")

	# --- After cooldown expires (1.0s tick + slack), peer 1 steals back ----
	game.tick(1.2)
	_check(game.steal_cooldown <= 0.0, "cooldown should expire after 1.2s tick")
	_check(game.try_steal_crown(1, 2), "peer 1 steal-back should succeed once cooldown expires")
	_check(game.holder_peer_id == 1, "holder should be peer 1 again")

	# --- Death drops the Crown; peer 3 picks it up -------------------------
	game.drop_crown(Vector2(1024.0, 288.0))
	_check(game.holder_peer_id == -1, "holder should be -1 (dropped) after drop_crown")
	_check(game.dropped_pos == Vector2(1024.0, 288.0), "dropped_pos should record safe spot")
	_check(game.pickup_dropped_crown(3), "peer 3 should pick up the dropped Crown")
	_check(game.holder_peer_id == 3, "holder should be peer 3 after pickup")

	# --- Hold past target_hold ends match with peer 3 as winner ------------
	game.tick(21.0)
	_check(_match_done, "crown_match_finished should fire when target_hold_sec is reached")
	_check(int(_final_results.get("winner_id", -9)) == 3, "peer 3 should win the match")

	game.queue_free()
	return false

func _on_crown_match_finished(results: Dictionary) -> void:
	_match_done = true
	_final_results = results

func _check(condition: bool, label: String) -> void:
	if not condition:
		push_error("M81 check failed: " + label)
		_ok = false