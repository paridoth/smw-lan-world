extends Node

## Global World State (M30) — live, networked Switch Palace unlocks that
## propagate instantly across all peers/areas. Host-authoritative via RPCs;
## offline/local-test fallback applies state directly.

signal switch_palace_unlocked(color_name: String, unlocked_by_peer: int)
signal exit_unlocked(stage_id: String, exit_type: String, unlocked_by_peer: int)
signal dragon_coin_collected(stage_id: String, coin_index: int)
signal stage_all_dragon_coins_collected(stage_id: String)
signal world_state_synced()
signal world_saved(save_path: String)
signal world_loaded(save_path: String)
## M67 — emitted once when the full Special World sweep unlocks the
## permanent Autumn Overworld palette reward.
signal autumn_palette_changed(unlocked: bool)

## Bump when the save-file schema changes.
const SAVE_VERSION: int = 1
## Default directory (under user://) for world saves.
const SAVE_DIR: String = "user://saves"

## M67 — The eight Special World expert stages. Clearing a normal (or
## secret) exit in ALL of them permanently unlocks the Autumn Overworld
## palette across the campaign.
const SPECIAL_STAGE_IDS: Array[String] = [
	"special_1_gnarly",
	"special_2_tubular",
	"special_3_way_cool",
	"special_4_awesome",
	"special_5_groovy",
	"special_6_mondo",
	"special_7_outrageous",
	"special_8_funky",
]

## Every stage hides exactly this many Dragon Coins (SMW convention).
const DRAGON_COINS_PER_STAGE: int = 5
## Full campaign exit target (normal + secret exits across all stages).
const CAMPAIGN_TARGET_EXITS: int = 96

## color_name -> bool (true once that Switch Palace has been activated).
var switch_palaces: Dictionary = {"yellow": false, "green": false, "red": false, "blue": false}
## stage_id -> {"normal": bool, "secret": bool} exit unlock flags.
var unlocked_exits: Dictionary = {}
## stage_id -> Array[int] of collected dragon coin indices (0..4).
var dragon_coins: Dictionary = {}
var total_exits_count: int = 0
## M67 — true once every SPECIAL_STAGE_IDS stage has a cleared exit.
var autumn_palette_unlocked: bool = false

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

# ---------------------------------------------------- dragon coin API (M33)

## Collects dragon coin `coin_index` (0..4) for `stage_id`. Returns false when
## arguments are invalid or the coin was already collected, true on success.
func collect_dragon_coin(stage_id: String, coin_index: int) -> bool:
	if stage_id == "":
		return false
	if coin_index < 0 or coin_index >= DRAGON_COINS_PER_STAGE:
		return false
	if not dragon_coins.has(stage_id):
		dragon_coins[stage_id] = []
	var indices: Array = dragon_coins[stage_id]
	if indices.has(coin_index):
		return false
	indices.append(coin_index)
	indices.sort()
	dragon_coins[stage_id] = indices
	emit_signal("dragon_coin_collected", stage_id, coin_index)
	if indices.size() >= DRAGON_COINS_PER_STAGE:
		emit_signal("stage_all_dragon_coins_collected", stage_id)
	return true

## Number of Dragon Coins collected so far in `stage_id`.
func get_stage_dragon_coin_count(stage_id: String) -> int:
	if not dragon_coins.has(stage_id):
		return 0
	return (dragon_coins[stage_id] as Array).size()

## True once all DRAGON_COINS_PER_STAGE coins are collected in `stage_id`.
func is_stage_dragon_coins_complete(stage_id: String) -> bool:
	return get_stage_dragon_coin_count(stage_id) >= DRAGON_COINS_PER_STAGE

## Total Dragon Coins collected across every stage (campaign tracker).
func get_total_dragon_coins() -> int:
	var total: int = 0
	for key in dragon_coins:
		total += (dragon_coins[key] as Array).size()
	return total

## Aggregated exit/coin progress for the pause-menu tracker.
func get_progress_summary() -> Dictionary:
	var switches_unlocked: int = 0
	for key in switch_palaces:
		if bool(switch_palaces[key]):
			switches_unlocked += 1
	var perfect_stages: int = 0
	for key in dragon_coins:
		if (dragon_coins[key] as Array).size() >= DRAGON_COINS_PER_STAGE:
			perfect_stages += 1
	return {
		"exits": total_exits_count,
		"target_exits": CAMPAIGN_TARGET_EXITS,
		"switches_unlocked": switches_unlocked,
		"dragon_coins": get_total_dragon_coins(),
		"perfect_stages": perfect_stages,
	}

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
	# M67: exit clears feed the Autumn Overworld palette reward check.
	check_autumn_palette_unlock()
	return true

## Convenience alias for campaign/goal callers: marks a stage exit cleared
## and (via unlock_exit) auto-checks the M67 Special World sweep reward.
func mark_exit_cleared(stage_id: String, exit_type: String = "normal", peer_id: int = 1) -> bool:
	return unlock_exit(stage_id, exit_type, peer_id)

## M67 — Returns true when all eight Special World stages have at least one
## cleared exit. On first completion sets autumn_palette_unlocked and emits
## autumn_palette_changed(true). Idempotent.
func check_autumn_palette_unlock() -> bool:
	if autumn_palette_unlocked:
		return true
	for stage_id in SPECIAL_STAGE_IDS:
		if not is_exit_unlocked(stage_id, "normal") and not is_exit_unlocked(stage_id, "secret"):
			return false
	autumn_palette_unlocked = true
	emit_signal("autumn_palette_changed", true)
	return true

# ------------------------------------------------------------------ reset

## Resets all switches/exits/dragon coins for tests or a fresh world.
func reset_state() -> void:
	for key in switch_palaces:
		switch_palaces[key] = false
	unlocked_exits.clear()
	dragon_coins.clear()
	total_exits_count = 0
	autumn_palette_unlocked = false

# ------------------------------------------------------------ save/load (M34)

## Serializes the current world progress (plus optional party rules) into a
## plain Dictionary suitable for JSON.stringify().
func to_save_dict(party_rules: Dictionary = {}) -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"saved_unix": Time.get_unix_time_from_system(),
		"switch_palaces": switch_palaces.duplicate(true),
		"unlocked_exits": unlocked_exits.duplicate(true),
		"dragon_coins": dragon_coins.duplicate(true),
		"total_exits_count": total_exits_count,
		"autumn_palette_unlocked": autumn_palette_unlocked,
		"party_rules": party_rules.duplicate(true),
	}

## Restores state from a save dictionary. Returns false when the dict is
## malformed (missing version or switch_palaces).
func from_save_dict(data: Dictionary) -> bool:
	if not data.has("version"):
		return false
	if not data.has("switch_palaces"):
		return false
	reset_state()
	var saved_switches: Dictionary = data["switch_palaces"]
	for key in saved_switches:
		if switch_palaces.has(str(key)):
			switch_palaces[key] = bool(saved_switches[key])
	var saved_exits: Dictionary = data.get("unlocked_exits", {})
	unlocked_exits.clear()
	for key in saved_exits:
		if saved_exits[key] is Dictionary:
			var flags: Dictionary = (saved_exits[key] as Dictionary).duplicate(true)
			unlocked_exits[str(key)] = flags
	var saved_coins: Dictionary = data.get("dragon_coins", {})
	dragon_coins.clear()
	for key in saved_coins:
		if saved_coins[key] is Array:
			var indices: Array[int] = []
			for element in saved_coins[key]:
				indices.append(int(element))
			dragon_coins[str(key)] = indices
	total_exits_count = 0
	for key in unlocked_exits:
		var flags: Dictionary = unlocked_exits[key]
		if bool(flags.get("normal", false)):
			total_exits_count += 1
		if bool(flags.get("secret", false)):
			total_exits_count += 1
	autumn_palette_unlocked = bool(data.get("autumn_palette_unlocked", false))
	emit_signal("world_state_synced")
	return true

## Sanitized save-file path for `world_name` under SAVE_DIR.
func get_save_path(world_name: String) -> String:
	var safe := world_name.strip_edges()
	if safe.is_empty():
		safe = "world"
	var chars: PackedStringArray = PackedStringArray()
	for i in range(safe.length()):
		var c := safe[i]
		if c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-.":
			chars.append(c)
		else:
			chars.append("_")
	return SAVE_DIR + "/" + "".join(chars) + ".json"

## Writes the current state to `file_path` as pretty-printed JSON, keeping an
## atomic `.bak` backup of any previous file. Returns a Godot Error code.
func save_to_file(file_path: String, party_rules: Dictionary = {}) -> Error:
	var dir_path := ProjectSettings.globalize_path(file_path.get_base_dir())
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	if FileAccess.file_exists(file_path):
		var existing := FileAccess.open(file_path, FileAccess.READ)
		if existing != null:
			var backup := FileAccess.open(file_path + ".bak", FileAccess.WRITE)
			if backup != null:
				backup.store_buffer(existing.get_buffer(existing.get_length()))
			existing.close()
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(to_save_dict(party_rules), "\t"))
	file.close()
	emit_signal("world_saved", file_path)
	return OK

## Loads a save from `file_path`, transparently falling back to the `.bak`
## backup when the primary file is missing or corrupt. Returns the parsed
## dictionary (or {} on failure).
func load_from_file(file_path: String) -> Dictionary:
	var candidates: Array[String] = [file_path]
	if not file_path.ends_with(".bak"):
		candidates.append(file_path + ".bak")
	for candidate in candidates:
		if not FileAccess.file_exists(candidate):
			continue
		var file := FileAccess.open(candidate, FileAccess.READ)
		if file == null:
			continue
		var text := file.get_as_text()
		file.close()
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			if from_save_dict(parsed):
				emit_signal("world_loaded", file_path)
				return parsed
	return {}