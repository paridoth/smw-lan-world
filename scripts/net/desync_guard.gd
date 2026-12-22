extends Node
## M93 — Desync & edge-case hardening suite support node.
##
## Host-authoritative netcode guards for the nastiest LAN party edge cases:
##   - Sequence & reconciliation tracking: drops duplicate/stale packets,
##     detects large seq gaps and requests a resync.
##   - Authoritative claim/grab arbitration: prevents dual-ownership desync
##     on simultaneous item grabs (deterministic lowest-peer-id tie-break).
##   - Disconnect cleanup: releases every carried/owned item so no orphaned
##     locks survive a mid-carry disconnect.
##   - Area membership tracking with deterministic SHA-256 world checksums
##     for host/client desync detection.

signal resync_requested(peer_id: int, reason: String)
signal item_released_on_disconnect(item_id: String, peer_id: int, drop_pos: Vector2)

## Sequence gap beyond which a resync is requested (packets).
const SEQ_GAP_TOLERANCE := 5

## peer_id -> last accepted sequence number.
var _last_seq: Dictionary = {}

## item_id -> owning peer_id (only present while claimed).
var _item_owners: Dictionary = {}

## peer_id -> area_id (a peer belongs to AT MOST one area at a time).
var _peer_areas: Dictionary = {}


# ------------------------------------------------- sequence & reconciliation

## Accepts a packet iff its seq advances this peer's window. Returns a result
## dictionary: { accepted: bool, gap_detected?: bool, reason?: String }.
func accept_packet(peer_id: int, seq: int, _payload: Dictionary) -> Dictionary:
	if not _last_seq.has(peer_id):
		_last_seq[peer_id] = seq - 1
	var last: int = int(_last_seq[peer_id])
	if seq <= last:
		return {"accepted": false, "reason": "stale_or_duplicate"}
	if seq > last + SEQ_GAP_TOLERANCE:
		_last_seq[peer_id] = seq
		resync_requested.emit(peer_id, "seq_gap")
		return {"accepted": true, "gap_detected": true}
	_last_seq[peer_id] = seq
	return {"accepted": true, "gap_detected": false}


# --------------------------------------------- authoritative claim arbitration

## Claims item_id for peer_id. Returns true on success; false if the item is
## already owned by another peer (prevents dual-ownership desync).
func try_claim_item(item_id: String, peer_id: int, _pos: Vector2) -> bool:
	if _item_owners.has(item_id):
		return int(_item_owners[item_id]) == peer_id
	_item_owners[item_id] = peer_id
	return true


## Deterministically resolves a simultaneous grab race: the lowest peer_id
## wins ownership and is returned. All contenders are recorded as resolved;
## losers get nothing. Returns the winner's peer_id (-1 if no contenders).
func resolve_simultaneous_claims(item_id: String, contender_peer_ids: Array[int], _pos: Vector2) -> int:
	if contender_peer_ids.is_empty():
		return -1
	var winner := contender_peer_ids[0]
	for peer_id in contender_peer_ids:
		if peer_id < winner:
			winner = peer_id
	_item_owners[item_id] = winner
	return winner


## Releases EVERY item owned by peer_id, drops its seq tracker entry and area
## membership, emits item_released_on_disconnect for each released item, and
## returns the list of released item IDs (zero orphaned locks!).
func handle_peer_disconnect(peer_id: int, last_known_pos: Vector2) -> Array[String]:
	var released: Array[String] = []
	var keys: Array = _item_owners.keys()
	for key in keys:
		if int(_item_owners[key]) == peer_id:
			released.append(String(key))
			_item_owners.erase(key)
			item_released_on_disconnect.emit(String(key), peer_id, last_known_pos)
	_last_seq.erase(peer_id)
	_peer_areas.erase(peer_id)
	return released


# --------------------------------------- area membership & checksum verifier

## Moves peer_id into area_id. A peer belongs to AT MOST one area at a time,
## so rapid warp chains leave no ghost duplicates behind.
func set_peer_area(peer_id: int, area_id: String) -> void:
	_peer_areas[peer_id] = area_id


func get_peers_in_area(area_id: String) -> Array[int]:
	var peers: Array[int] = []
	for peer_id in _peer_areas.keys():
		if String(_peer_areas[peer_id]) == area_id:
			peers.append(int(peer_id))
	return peers


## Deterministic sorted-key canonicalization + SHA-256 of the state dictionary,
## so insertion order never changes the hash. Returns lowercase hex digest.
func compute_world_checksum(state_dict: Dictionary) -> String:
	var canonical := _canonicalize(state_dict)
	var digest := canonical.sha256_text()
	return digest


static func _canonicalize(value: Variant) -> String:
	if value is Dictionary:
		var dict: Dictionary = value
		var keys_sorted := dict.keys()
		keys_sorted.sort()
		var parts: Array[String] = []
		for key in keys_sorted:
			parts.append("%s=%s" % [str(key), _canonicalize(dict[key])])
		return "{" + ",".join(parts) + "}"
	if value is Array:
		var arr: Array = value
		var elems: Array[String] = []
		for elem in arr:
			elems.append(_canonicalize(elem))
		return "[" + ",".join(elems) + "]"
	return str(value)