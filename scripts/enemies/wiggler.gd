extends "res://scripts/enemies/enemy_base.gd"
class_name Wiggler

## M44 — Wiggler, the classic SMW 5-segment caterpillar.
## Stomping does NOT defeat it — it turns RED and ENRAGED, charging faster
## toward its attacker! Only stars, shells, or Yoshi finish it off.

signal enraged(by_peer_id: int)

const CALM_SPEED: float = 40.0
const ENRAGED_SPEED: float = 118.0
const SEGMENT_COUNT: int = 5

var is_enraged: bool = false

var _segments: Array[ColorRect] = []

func _ready() -> void:
	enemy_type = "wiggler"
	fire_immune = true
	yoshi_edible = false
	super()
	for i in range(SEGMENT_COUNT):
		var seg := ColorRect.new()
		seg.color = Color("#e8c832")  # classic yellow caterpillar segments!
		seg.custom_minimum_size = Vector2(12.0, 12.0)
		seg.size = Vector2(12.0, 12.0)
		seg.position = Vector2(-6.0 + float(i) * 8.0 - 16.0, -12.0)
		add_child(seg)
		_segments.append(seg)

func _set_enraged_colors() -> void:
	for seg in _segments:
		seg.color = Color("#c83030")  # red rage!

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	if not is_defeated and source in ["stomp", "spin_stomp"] and can_be_hurt_by(source):
		# Classic SMW: stomps only make Wiggler angry!
		is_enraged = true
		_set_enraged_colors()
		enraged.emit(by_peer_id)
		return {"result": "enraged", "points": 100, "is_1up": false}
	return super.apply_hit(source, by_peer_id, combo_index)

func step_wiggler(delta: float, players: Array = []) -> void:
	if is_defeated or not is_active:
		return
	if is_enraged and players.size() > 0:
		# Steer toward the nearest living player.
		var best_dist: float = INF
		var best_peer: CharacterBody2D = null
		for p in players:
			if p == null or not (p is CharacterBody2D):
				continue
			var dead_flag: Variant = p.get("is_dead")
			if dead_flag != null and bool(dead_flag):
				continue
			var dist: float = global_position.distance_to((p as CharacterBody2D).global_position)
			if dist < best_dist:
				best_dist = dist
				best_peer = p as CharacterBody2D
		if best_peer != null:
			facing = 1 if best_peer.global_position.x > global_position.x else -1
	var spd: float = ENRAGED_SPEED if is_enraged else CALM_SPEED
	velocity.x = spd * float(facing)
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
	move_and_slide()
	if is_on_wall():
		facing = -facing