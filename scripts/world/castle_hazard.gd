extends Node2D
class_name CastleHazard

## M43 — Castle & Fortress hazards: rotating firebar, orbiting ball 'n' chain,
## and the leaping podoboo lava bubble.

@export var hazard_type: String = "firebar"   # 'firebar' | 'podoboo' | 'ball_and_chain'
@export var length_radius: float = 64.0
@export var angular_speed: float = 2.0
@export var angle: float = 0.0
@export var leap_vel_y: float = -340.0
@export var leap_gravity: float = 520.0
@export var podoboo_offset_y: float = 0.0
@export var podoboo_vel_y: float = 0.0

var _wait_timer: float = 0.0

func get_tip_world_pos() -> Vector2:
	if hazard_type == "podoboo":
		return global_position + Vector2(0.0, podoboo_offset_y)
	return global_position + Vector2(cos(angle), sin(angle)) * length_radius

func step_hazard(delta: float) -> void:
	match hazard_type:
		"firebar", "ball_and_chain":
			angle += angular_speed * delta
		"podoboo":
			if _wait_timer > 0.0:
				_wait_timer -= delta
				return
			if podoboo_vel_y == 0.0 and is_equal_approx(podoboo_offset_y, 0.0):
				podoboo_vel_y = leap_vel_y
			podoboo_offset_y += podoboo_vel_y * delta
			podoboo_vel_y += leap_gravity * delta
			if podoboo_offset_y >= 0.0:
				podoboo_offset_y = 0.0
				podoboo_vel_y = 0.0
				_wait_timer = 1.0