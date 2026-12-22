extends "res://scripts/enemies/enemy_base.gd"
class_name Lakitu

## M39 — Lakitu rides his cloud above the action and tosses Spinies.
## Defeat him while riding and he flees, leaving the STEALABLE cloud
## behind: any player can mount it and fly freely for CLOUD_DURATION.

signal spiny_tossed(spawn_pos: Vector2)
signal cloud_available(cloud_pos: Vector2)
signal cloud_mounted(peer_id: int)
signal cloud_expired()

const FOLLOW_SPEED: float = 95.0
const TOSS_INTERVAL: float = 2.8
const CLOUD_DURATION: float = 12.0
const CLOUD_FLY_SPEED: float = 130.0

var state: String = "riding"  # 'riding' | 'cloud_empty' | 'cloud_ridden' | 'expired'
var toss_timer: float = TOSS_INTERVAL
var cloud_timer: float = CLOUD_DURATION
var cloud_rider: Node = null

func _ready() -> void:
	enemy_type = "lakitu"
	super()
	var cloud := ColorRect.new()
	cloud.color = Color.WHITE
	cloud.custom_minimum_size = Vector2(30.0, 10.0)
	cloud.size = Vector2(30.0, 10.0)
	cloud.position = Vector2(-15.0, -4.0)
	add_child(cloud)
	var head := ColorRect.new()
	head.color = Color("#e8d0a0")
	head.custom_minimum_size = Vector2(10.0, 8.0)
	head.size = Vector2(10.0, 8.0)
	head.position = Vector2(-5.0, -12.0)
	add_child(head)
	var shell := ColorRect.new()
	shell.color = Color("#3aa63a")
	shell.custom_minimum_size = Vector2(14.0, 10.0)
	shell.size = Vector2(14.0, 10.0)
	shell.position = Vector2(-7.0, -22.0)
	add_child(shell)

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	if state == "riding" and can_be_hurt_by(source):
		# Lakitu flees but leaves his cloud behind for the players to grab!
		state = "cloud_empty"
		is_defeated = false
		collision_layer = 16  # Interactable layer.
		cloud_timer = CLOUD_DURATION
		cloud_available.emit(global_position)
		return {"result": "cloud_left", "points": 200, "is_1up": false}
	return super.apply_hit(source, by_peer_id, combo_index)

func mount_cloud(player: Node) -> bool:
	if state != "cloud_empty" or player == null:
		return false
	state = "cloud_ridden"
	cloud_rider = player
	cloud_mounted.emit(int(player.get("peer_id")))
	return true

func step_lakitu(delta: float, players: Array = [], input_dir: Vector2 = Vector2.ZERO) -> void:
	if is_defeated:
		return
	match state:
		"riding":
			var target_x: float = _nearest_player_x(players)
			if is_finite(target_x):
				facing = 1 if target_x > global_position.x else -1
				global_position.x = move_toward(global_position.x, target_x, FOLLOW_SPEED * delta)
			toss_timer -= delta
			if toss_timer <= 0.0:
				toss_timer = TOSS_INTERVAL
				spiny_tossed.emit(global_position)
		"cloud_empty", "cloud_ridden":
			if state == "cloud_ridden" and cloud_rider != null:
				global_position += input_dir * CLOUD_FLY_SPEED * delta
				var rider := cloud_rider as Node2D
				if rider != null:
					rider.global_position = global_position
			cloud_timer -= delta
			if cloud_timer <= 0.0:
				state = "expired"
				is_defeated = true
				visible = false
				cloud_expired.emit()
		_:
			pass

func _nearest_player_x(players: Array) -> float:
	var best_dx: float = INF
	var target_x: float = global_position.x
	for p in players:
		if p == null or not (p is Node):
			continue
		var pv: Variant = (p as Node).get("global_position")
		if typeof(pv) != TYPE_VECTOR2:
			continue
		var dead: Variant = (p as Node).get("is_dead")
		if dead != null and bool(dead):
			continue
		var px: float = (pv as Vector2).x
		var dx: float = absf(px - global_position.x)
		if dx < best_dx:
			best_dx = dx
			target_x = px
	return target_x