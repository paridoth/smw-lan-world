extends Node2D
class_name BossRushArena

## M82 — Co-op Boss Rush Arena. Host-authoritative gauntlet chaining all 7
## distinct SMW boss archetypes back-to-back in a shared arena, with
## co-op HP scaling (player count), inter-wave supply drops, per-boss
## split times, and a full victory summary on completion.

signal rush_started(player_count: int, total_waves: int)
signal wave_started(wave_index: int, boss_id: String, boss_node: Node)
signal wave_cleared(wave_index: int, boss_id: String, split_sec: float, supply_drop: String)
signal rush_completed(total_time_sec: float, splits: Array)
signal rush_failed(wave_index: int, reason: String)

## The 7-wave gauntlet, ordered by difficulty/arcade progression.
const BOSS_GAUNTLET: Array[Dictionary] = [
	{ "id": "reznor",            "display_name": "Reznor Wheel",           "script": "res://scripts/bosses/reznor_boss.gd" },
	{ "id": "koopaling_tilter",  "display_name": "Iggy & Larry Tilter",    "script": "res://scripts/bosses/koopaling_a.gd", "archetype": "tilter" },
	{ "id": "koopaling_climber", "display_name": "Morton & Roy Climber",   "script": "res://scripts/bosses/koopaling_a.gd", "archetype": "climber" },
	{ "id": "koopaling_pipe",    "display_name": "Lemmy & Wendy Pipe Decoy", "script": "res://scripts/bosses/koopaling_b.gd", "archetype": "pipe_decoy" },
	{ "id": "koopaling_spinner", "display_name": "Ludwig Fire Spinner",    "script": "res://scripts/bosses/koopaling_b.gd", "archetype": "fire_spinner" },
	{ "id": "big_boo",           "display_name": "Big Boo",                "script": "res://scripts/bosses/big_boo_boss.gd" },
	{ "id": "clown_car",         "display_name": "Bowser Clown Car Finale", "script": "res://scripts/bosses/clown_car_boss.gd" },
]

## Deterministic inter-wave supply drop rotation.
const SUPPLY_DROP_ROTATION: Array[String] = ["mushroom", "fire_flower", "cape_feather"]

var active: bool = false
var completed: bool = false
var wave_index: int = 0
var player_count: int = 1
var total_elapsed_sec: float = 0.0
var wave_elapsed_sec: float = 0.0
var splits: Array = []
var current_boss: Node = null

func _reset_state(count: int) -> void:
	active = false
	completed = false
	wave_index = 0
	player_count = maxi(1, count)
	total_elapsed_sec = 0.0
	wave_elapsed_sec = 0.0
	splits.clear()
	if current_boss != null and is_instance_valid(current_boss):
		current_boss.free()
	current_boss = null

func _spawn_wave_boss(index: int) -> Node:
	var wave: Dictionary = BOSS_GAUNTLET[index]
	var boss_script: Script = load(wave["script"])
	var boss: Node = boss_script.new()
	if wave.has("archetype") and "archetype" in boss:
		boss.set("archetype", wave["archetype"])
	add_child(boss)
	current_boss = boss
	boss.set("hp_per_extra_player", int(boss.get("hp_per_extra_player")))
	if boss.has_method("scale_for_players"):
		boss.call("scale_for_players", player_count)
	return boss

func start_boss_rush(count: int = 2) -> Node:
	_reset_state(count)
	active = true
	rush_started.emit(player_count, BOSS_GAUNTLET.size())
	wave_index = 0
	var boss: Node = _spawn_wave_boss(wave_index)
	wave_started.emit(wave_index, String(BOSS_GAUNTLET[wave_index]["id"]), boss)
	return boss

func advance_timer(delta: float) -> void:
	if not active:
		return
	wave_elapsed_sec += delta
	total_elapsed_sec += delta

func notify_current_boss_defeated() -> Dictionary:
	if not active:
		return {}
	if current_boss != null and is_instance_valid(current_boss):
		current_boss.free()
	var split_sec: float = wave_elapsed_sec
	wave_elapsed_sec = 0.0
	splits.append({ "wave_index": wave_index, "boss_id": String(BOSS_GAUNTLET[wave_index]["id"]), "split_sec": split_sec })
	var supply_drop: String = SUPPLY_DROP_ROTATION[wave_index % SUPPLY_DROP_ROTATION.size()]
	wave_cleared.emit(wave_index, String(BOSS_GAUNTLET[wave_index]["id"]), split_sec, supply_drop)
	if wave_index + 1 < BOSS_GAUNTLET.size():
		wave_index += 1
		var next_boss: Node = _spawn_wave_boss(wave_index)
		wave_started.emit(wave_index, String(BOSS_GAUNTLET[wave_index]["id"]), next_boss)
	else:
		active = false
		completed = true
		rush_completed.emit(total_elapsed_sec, splits.duplicate())
	return get_status()

func fail_rush(reason: String = "all_players_down") -> void:
	active = false
	rush_failed.emit(wave_index, reason)

func get_status() -> Dictionary:
	return {
		"active": active,
		"completed": completed,
		"wave_index": wave_index,
		"total_waves": BOSS_GAUNTLET.size(),
		"player_count": player_count,
		"total_elapsed_sec": total_elapsed_sec,
		"splits": splits.duplicate(true),
	}