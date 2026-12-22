extends "res://scripts/bosses/boss_base.gd"
class_name BigBooBoss

## M49 — Classic SMW Ghost House Secret Boss. Big Boo cycles between a visible
## (vulnerable ONLY to Grab Blocks / shells) state and an invisible/phasing state
## used to relocate. Defeating him unlocks the stage's secret Ghost House exit.

const VISIBLE_DURATION: float = 3.2
const INVISIBLE_DURATION: float = 2.0
const DRIFT_SPEED: float = 52.0
const RELOCATE_MULTIPLIER: float = 1.4

signal visibility_phase_changed(is_materialized: bool)
signal secret_ghost_exit_unlocked(stage_id: String, by_peer_id: int)

@export var stage_id: String = "ghost_house_1"

var is_materialized: bool = true
var phase_timer: float = VISIBLE_DURATION

var _ghost_visual: ColorRect

func _ready() -> void:
	boss_name = "Big Boo"
	base_hp = 3
	can_stomp = false
	fire_immune = true
	cape_immune = true
	super()
	_ghost_visual = ColorRect.new()
	_ghost_visual.name = "GhostVisual"
	_ghost_visual.color = Color(1.0, 1.0, 1.0, 1.0)
	_ghost_visual.size = Vector2(44.0, 44.0)
	_ghost_visual.position = -_ghost_visual.size * 0.5 + Vector2(0.0, -26.0)
	add_child(_ghost_visual)

func _set_materialized_alpha(alpha: float) -> void:
	modulate.a = alpha
	if _ghost_visual != null:
		_ghost_visual.modulate.a = alpha

func _phase_out() -> void:
	is_materialized = false
	phase_timer = INVISIBLE_DURATION
	_set_materialized_alpha(0.25)
	visibility_phase_changed.emit(false)

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	if is_defeated:
		return {"result": "ignored", "points": 0, "is_1up": false}
	if not is_materialized:
		return {"result": "phased", "points": 0, "is_1up": false}
	if source != "grab_block" and source != "shell":
		return {"result": "blocked", "points": 0, "is_1up": false}
	var res: Dictionary = super.apply_hit("shell", by_peer_id, combo_index)
	match String(res.get("result", "")):
		"damaged":
			_phase_out()
		"defeated":
			var ws: Node = get_node_or_null("/root/WorldState")
			if ws != null:
				ws.call("unlock_exit", stage_id, "secret", by_peer_id)
			secret_ghost_exit_unlocked.emit(stage_id, by_peer_id)
	return res

func _drift_toward_players(delta: float, players: Array) -> void:
	var best_dist: float = INF
	var target: Vector2 = global_position
	var found: bool = false
	for p in players:
		if not (p is Node2D):
			continue
		var dead_flag: Variant = (p as Node).get("is_dead")
		if dead_flag != null and bool(dead_flag):
			continue
		var dist: float = global_position.distance_to((p as Node2D).global_position)
		if dist < best_dist:
			best_dist = dist
			target = (p as Node2D).global_position
			found = true
	if not found:
		return
	var dir: Vector2 = target - global_position
	if dir.length_squared() <= 4.0:
		return
	var speed: float = DRIFT_SPEED * RELOCATE_MULTIPLIER if not is_materialized else DRIFT_SPEED
	global_position += dir.normalized() * speed * delta

func step_big_boo(delta: float, players: Array = []) -> void:
	if is_defeated or not is_active:
		return
	step_boss_timers(delta)
	phase_timer -= delta
	if phase_timer <= 0.0:
		is_materialized = not is_materialized
		phase_timer = VISIBLE_DURATION if is_materialized else INVISIBLE_DURATION
		modulate.a = 1.0 if is_materialized else 0.25
		if _ghost_visual != null:
			_ghost_visual.modulate.a = modulate.a
		visibility_phase_changed.emit(is_materialized)
	_drift_toward_players(delta, players)