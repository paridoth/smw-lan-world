extends Node

## Global World State (M30) — live, networked Switch Palace unlocks that
## propagate instantly across all peers/areas. Host-authoritative via RPCs;
## offline/local-test fallback applies state directly.

signal switch_palace_unlocked(color_name: String, unlocked_by_peer: int)
signal exit_unlocked(stage_id: String, exit_type: String, unlocked_by_peer: int)
signal dragon_coin_collected(stage_id: String, coin_index: int)
signal world_state_synced()

## color_name -> bool (true once that Switch Palace has been activated).
var switch_palaces: Dictionary = {"yellow": false, "green": false, "red": false, "blue": false}
## stage_id -> {"normal": bool, "secret": bool} exit unlock flags.
var unlocked_exits: Dictionary = {}
## stage_id -> Array[int] of collected dragon coin indices (0..4).
var dragon_coins: Dictionary = {}
var total_exits_count: int = 0

# ------------------------------------------------------------------ queries

func is_switch_unlocked(color_name: String) -> bool:
	return bool(switch_palaces.get(color_name, false))

## True once this stage's exit of the given type has been unlocked (M31).
func is_exit_unlocked(stage_id: String, exit_type: String = "normal") -> bool:
	if not unlocked_exits.has(stage_id):
		return false
	var flags: Dictionary = unlocked_exits[stage_id]
	return bool(flags.get(exit_type, false))

# ------------------------------------------------------------------ unlock API

## Unlocks a Switch Palace live. Returns false when the color is unknown or
## already unlocked (idempotent), true otherwise.
func unlock_switch_palace(color_name: String, peer_id: int = 1) -> bool:
	if not switch_palaces.has(color_name):
		return false
	if bool(switch_palaces[color_name]):
		return false
	var mp := multiplayer.multiplayer_peer
	if mp != null and mp.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		if multiplayer.is_server():
			_rpc_apply_switch_palace.rpc(color_name, peer_id)
		else:
			_rpc_request_switch_palace.rpc_id(1, color_name)
	else:
		# Offline / local test: apply directly.
		switch_palaces[color_name] = true
		emit_signal("switch_palace_unlocked", color_name, peer_id)
	return true

# ------------------------------------------------------------------ RPCs

@rpc("any_peer", "call_local", "reliable")
func _rpc_request_switch_palace(color_name: String) -> void:
	# Server validates the request before broadcasting the unlock.
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not switch_palaces.has(color_name):
		return
	if bool(switch_palaces[color_name]):
		return
	_rpc_apply_switch_palace.rpc(color_name, sender_id)

@rpc("authority", "call_local", "reliable")
func _rpc_apply_switch_palace(color_name: String, peer_id: int) -> void:
	if not switch_palaces.has(color_name):
		return
	switch_palaces[color_name] = true
	emit_signal("switch_palace_unlocked", color_name, peer_id)

# ------------------------------------------------------------------ exit unlock API (M31)

## Unlocks a stage exit. Validates exit_type; returns false when the exit is
## already unlocked (idempotent), true on a fresh unlock.
func unlock_exit(stage_id: String, exit_type: String = "normal", peer_id: int = 1) -> bool:
	if stage_id == "":
		return false
	if exit_type != "normal" and exit_type != "secret":
		return false
	if not unlocked_exits.has(stage_id):
		unlocked_exits[stage_id] = {"normal": false, "secret": false}
	var flags: Dictionary = unlocked_exits[stage_id]
	if bool(flags.get(exit_type, false)):
		return false
	flags[exit_type] = true
	total_exits_count += 1
	emit_signal("exit_unlocked", stage_id, exit_type, peer_id)
	return true

# ------------------------------------------------------------------ reset

## Resets all switches/exits/dragon coins for tests or a fresh world.
func reset_state() -> void:
	for key in switch_palaces:
		switch_palaces[key] = false
	unlocked_exits.clear()
	dragon_coins.clear()
	total_exits_count = 0