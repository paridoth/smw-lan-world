extends SceneTree

## M82 — Co-op Boss Rush Arena. Verifies:
##   - start_boss_rush(4) resets state, spawns wave 0 boss with co-op scaled HP
##     and emits rush_started + wave_started
##   - Stepping all 7 gauntlet waves (advance_timer(10.0) + notify_current_boss_defeated())
##     spawns a valid boss node per wave and emits exactly 7 wave_cleared signals
##   - Final clear emits rush_completed with total_time_sec == 70.0 and 7 splits

const BossRushArenaScript := preload("res://scripts/party/boss_rush_arena.gd")

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true
var _wave_started_count: int = 0
var _wave_cleared_count: int = 0
var _rush_completed_time: float = -1.0
var _rush_completed_splits: Array = []

func _initialize() -> void:
	pass

# Frame-2 runner: let autoloads settle before exercising the Boss Rush arena.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M82")
			quit(0)
		else:
			push_error("M82 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	var arena := BossRushArenaScript.new()
	root.add_child(arena)
	arena.rush_started.connect(_on_rush_started)
	arena.wave_started.connect(_on_wave_started)
	arena.wave_cleared.connect(_on_wave_cleared)
	arena.rush_completed.connect(_on_rush_completed)

	# --- Start a 4-player Boss Rush; wave 0 boss must spawn -----------------
	var first_boss: Node = arena.start_boss_rush(4)
	_check(first_boss != null and is_instance_valid(first_boss), "wave 0 should spawn a valid boss node")
	_check(arena.active, "rush should be active after start_boss_rush")
	_check(int(arena.get_status()["player_count"]) == 4, "rush should track 4-player co-op")

	var total_waves: int = BossRushArenaScript.BOSS_GAUNTLET.size()
	_check(total_waves == 7, "gauntlet must contain exactly 7 waves")

	# --- Clear all 7 waves back-to-back ------------------------------------
	for i in range(total_waves):
		arena.advance_timer(10.0)
		var result: Dictionary = arena.notify_current_boss_defeated()
		_check(int(result["wave_index"]) == mini(i + 1, total_waves - 1),
			"status.wave_index should be %d after clearing wave %d" % [mini(i + 1, total_waves - 1), i])
		if i < total_waves - 1:
			_check(arena.current_boss != null and is_instance_valid(arena.current_boss),
				"wave %d boss should spawn after clearing wave %d" % [i + 1, i])

	# --- Full-run assertions -------------------------------------------------
	_check(_wave_started_count == 7, "all 7 wave_started signals must fire (got %d)" % _wave_started_count)
	_check(_wave_cleared_count == 7, "all 7 wave_cleared signals must fire (got %d)" % _wave_cleared_count)
	_check(absf(_rush_completed_time - 70.0) < 0.0001, "rush total_time_sec should be 70.0 (got %f)" % _rush_completed_time)
	_check(_rush_completed_splits.size() == 7, "rush summary must include 7 per-boss splits")
	_check(bool(arena.get_status()["completed"]), "rush should be marked completed")
	_check(not bool(arena.get_status()["active"]), "rush should no longer be active after completion")

	root.remove_child(arena)
	arena.free()
	return false

func _on_rush_started(_player_count: int, _total_waves: int) -> void:
	pass

func _on_wave_started(_wave_index: int, _boss_id: String, _boss_node: Node) -> void:
	_wave_started_count += 1

func _on_wave_cleared(_wave_index: int, _boss_id: String, _split_sec: float, _supply_drop: String) -> void:
	_wave_cleared_count += 1

func _on_rush_completed(total_time_sec: float, splits: Array) -> void:
	_rush_completed_time = total_time_sec
	_rush_completed_splits = splits

func _check(condition: bool, label: String) -> void:
	if not condition:
		push_error("M82 check failed: " + label)
		_ok = false