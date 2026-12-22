extends "res://scripts/enemies/enemy_base.gd"
class_name Swooper

## M39 — Swooper: a ceiling-perched cavern bat. When a player approaches
## from below it dives off its perch in a swoop, then glides through the air.

const TRIGGER_DIST_X: float = 140.0
const SWOOP_SPEED_X: float = 110.0
const DIVE_SPEED_Y: float = 95.0

var state: String = "perched"  # 'perched' | 'diving' | 'gliding'
var target_y: float = 0.0

func _ready() -> void:
	enemy_type = "swooper"
	super()
	var wings := ColorRect.new()
	wings.color = Color("#5c2d7c")
	wings.custom_minimum_size = Vector2(20.0, 6.0)
	wings.size = Vector2(20.0, 6.0)
	wings.position = Vector2(-10.0, -14.0)
	add_child(wings)
	var body := ColorRect.new()
	body.color = Color("#3aa63a")
	body.custom_minimum_size = Vector2(12.0, 12.0)
	body.size = Vector2(12.0, 12.0)
	body.position = Vector2(-6.0, -12.0)
	add_child(body)

func step_swooper(delta: float, players: Array = []) -> void:
	if is_defeated or not is_active:
		return
	match state:
		"perched":
			for p in players:
				if p == null or not (p is Node):
					continue
				var pv: Variant = (p as Node).get("global_position")
				if typeof(pv) != TYPE_VECTOR2:
					continue
				var pp := pv as Vector2
				if absf(pp.x - global_position.x) <= TRIGGER_DIST_X and pp.y > global_position.y:
					facing = 1 if pp.x >= global_position.x else -1
					target_y = pp.y - 16.0
					state = "diving"
					break
		"diving":
			global_position.x += float(facing) * SWOOP_SPEED_X * delta
			global_position.y = minf(target_y, global_position.y + DIVE_SPEED_Y * delta)
			if global_position.y >= target_y:
				state = "gliding"
		"gliding":
			global_position.x += float(facing) * SWOOP_SPEED_X * delta
		_:
			pass