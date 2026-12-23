extends "res://scripts/enemies/enemy_base.gd"
class_name BossBase

signal boss_phase_changed(new_phase: int)
signal boss_hp_scaled(new_max_hp: int, new_hp: int, player_count: int)
signal boss_defeated(boss_name: String, last_hit_peer_id: int)

@export var boss_name: String = "Boss"
@export var base_hp: int = 3
@export var hp_per_extra_player: int = 2
@export var invuln_after_hit: float = 0.8

var boss_invuln_timer: float = 0.0
var current_phase: int = 1
var scaled_player_count: int = 1

func _ready() -> void:
	enemy_type = "boss"
	max_hp = base_hp
	hp = base_hp
	yoshi_edible = false
	star_immune = true
	super()

func scale_for_players(player_count: int) -> void:
	if is_defeated:
		return
	var clamped: int = maxi(1, player_count)
	if clamped <= scaled_player_count:
		return
	var delta_players: int = clamped - scaled_player_count
	scaled_player_count = clamped
	var added_hp: int = delta_players * hp_per_extra_player
	max_hp += added_hp
	hp += added_hp
	boss_hp_scaled.emit(max_hp, hp, scaled_player_count)

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	if boss_invuln_timer > 0.0:
		return {"result": "invuln", "points": 0, "is_1up": false}
	var res: Dictionary = super.apply_hit(source, by_peer_id, combo_index)
	if String(res["result"]) == "damaged":
		boss_invuln_timer = invuln_after_hit
	elif String(res["result"]) == "defeated":
		boss_defeated.emit(boss_name, by_peer_id)
	return res

func step_boss_timers(delta: float) -> void:
	if boss_invuln_timer > 0.0:
		boss_invuln_timer = maxf(0.0, boss_invuln_timer - delta)