extends SceneTree
## M93 — Desync & edge-case hardening tests.
##
## Covers the nastiest LAN party edge cases against scripts/net/desync_guard.gd:
##   1. Sequence hardening: duplicates/stale drops, gap -> resync_requested.
##   2. Simultaneous claim race: deterministic lowest-peer-id winner.
##   3. Mid-carry disconnect: all owned items released, no orphaned locks.
##   4. Rapid area warp + disconnect: zero ghost presence; deterministic
##      sorted-key checksums.

const GUARD_PATH := "res://scripts/net/desync_guard.gd"

var _ran: bool = false


func _initialize() -> void:
	pass


func _physics_process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_test()
	return true


# ------------------------------------------------------------------ test body

func _run_test() -> void:
	var ok := true
	var GuardScript: Script = load(GUARD_PATH)
	if GuardScript == null:
		print("FAIL: could not load desync guard")
		_finish(false)
		return

	# --- Test 1: sequence hardening (dup/stale drops, gap -> resync) ---
	var guard: Node = GuardScript.new()
	root.add_child(guard)
	var resync_events: Array[String] = []
	guard.resync_requested.connect(
		func(peer_id: int, reason: String) -> void: resync_events.append("%d:%s" % [peer_id, reason])
	)

	var payload := {"mask": 1, "x": 64.0}
	var r1: Dictionary = guard.accept_packet(2, 1, payload)
	var r2: Dictionary = guard.accept_packet(2, 2, payload)
	var r2dup: Dictionary = guard.accept_packet(2, 2, payload)
	var r1stale: Dictionary = guard.accept_packet(2, 1, payload)
	var rjump: Dictionary = guard.accept_packet(2, 10, payload)

	if not bool(r1.get("accepted", false)) or bool(r1.get("gap_detected", true)):
		print("FAIL: seq 1 should be accepted without gap")
		ok = false
	if not bool(r2.get("accepted", false)):
		print("FAIL: seq 2 should be accepted")
		ok = false
	if bool(r2dup.get("accepted", true)) or String(r2dup.get("reason", "")) != "stale_or_duplicate":
		print("FAIL: duplicate seq 2 must be rejected as stale_or_duplicate")
		ok = false
	if bool(r1stale.get("accepted", true)) or String(r1stale.get("reason", "")) != "stale_or_duplicate":
		print("FAIL: stale seq 1 must be rejected as stale_or_duplicate")
		ok = false
	if not bool(rjump.get("accepted", false)) or not bool(rjump.get("gap_detected", false)):
		print("FAIL: jump to seq 10 must be accepted with gap_detected")
		ok = false
	if resync_events.size() != 1 or resync_events[0] != "2:seq_gap":
		print("FAIL: expected exactly one '2:seq_gap' resync event, got %s" % str(resync_events))
		ok = false

	# --- Test 2: simultaneous claim race (deterministic winner) ---
	var contenders: Array[int] = [4, 2, 7]
	var winners: int = guard.resolve_simultaneous_claims("key_w2", contenders, Vector2(100.0, 100.0))
	if winners != 2:
		print("FAIL: lowest peer_id (2) should win the 'key_w2' race, got %d" % winners)
		ok = false
	var late_claim: bool = guard.try_claim_item("key_w2", 4, Vector2(100.0, 100.0))
	if late_claim:
		print("FAIL: peer 4 must NOT be able to claim 'key_w2' (owned by peer 2)")
		ok = false

	# --- Test 3: mid-carry disconnect releases all items ---
	if not guard.try_claim_item("shell_1", 2, Vector2(50.0, 200.0)):
		print("FAIL: peer 2 should be able to claim 'shell_1'")
		ok = false
	var release_events: Array[String] = []
	guard.item_released_on_disconnect.connect(
		func(item_id: String, _peer_id: int, _drop_pos: Vector2) -> void:
			release_events.append(item_id)
	)
	var released := guard.handle_peer_disconnect(2, Vector2(50.0, 200.0)) as Array
	if released.size() != 2 or not released.has("key_w2") or not released.has("shell_1"):
		print("FAIL: disconnect must release 'key_w2' and 'shell_1', got %s" % str(released))
		ok = false
	if release_events.size() != 2:
		print("FAIL: expected 2 item_released_on_disconnect events, got %d" % release_events.size())
		ok = false
	var peer4_claim: bool = guard.try_claim_item("key_w2", 4, Vector2(100.0, 100.0))
	if not peer4_claim:
		print("FAIL: peer 4 should cleanly claim 'key_w2' after peer 2 disconnected")
		ok = false

	# --- Test 4: rapid warp + disconnect leaves no ghosts; checksums ---
	guard.set_peer_area(3, "w1_1")
	guard.set_peer_area(3, "w2_1")
	guard.set_peer_area(3, "w3_1")
	guard.handle_peer_disconnect(3, Vector2.ZERO)
	for area_id in ["w1_1", "w2_1", "w3_1"]:
		var peers := guard.get_peers_in_area(area_id) as Array
		if not peers.is_empty():
			print("FAIL: ghost peer(s) %s present in %s" % [str(peers), area_id])
			ok = false

	var base_state := {"peers": 3, "coins": 10, "area": "w1_1"}
	var reordered_state := {"area": "w1_1", "coins": 10, "peers": 3}
	var mismatched_state := {"peers": 3, "coins": 9, "area": "w1_1"}
	var hash_a: String = guard.compute_world_checksum(base_state)
	var hash_b: String = guard.compute_world_checksum(reordered_state)
	var hash_c: String = guard.compute_world_checksum(mismatched_state)
	if hash_a == "" or hash_a != hash_b:
		print("FAIL: checksum must be identical for equal dicts with different key order")
		ok = false
	if hash_a == hash_c:
		print("FAIL: checksum must differ when state mismatches")
		ok = false

	guard.free()
	_finish(ok)


func _finish(success: bool) -> void:
	if success:
		print("PASS: M93")
		quit(0)
	else:
		print("FAIL: M93")
		quit(1)