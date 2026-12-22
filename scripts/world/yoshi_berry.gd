extends Area2D
class_name YoshiBerry

## M25 — Berries & Yoshi Wings: classic SMW berry pickups.
## red (10 -> mushroom bonus), pink (2 -> coin cloud), green (+20s timer),
## and the rare yoshi_wings berry that turns Yoshi blue and warps to
## Coin Heaven ('sky_bridges').

signal berry_eaten(berry_type: String, reward: String)

var berry_type: String = "red" # 'red', 'pink', 'green', 'yoshi_wings'
var is_eaten: bool = false

var _visual_root: Node2D = null
var _body_visual: ColorRect = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 16 # Layer 5 (bit 16): Interactable
	collision_mask = 4 | 16 # Player + Interactable

	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(12.0, 12.0)
	shape.shape = rect
	add_child(shape)

	_build_visuals()

# ------------------------------------------------------------------ public API

## A Yoshi eats this berry. Returns the reward string ('', 'berry_red',
## 'mushroom_bonus', 'coin_cloud', 'time_bonus_20', 'coin_heaven_warp').
func consume_by_yoshi(yoshi: Node, network_manager: Node = null) -> String:
	if is_eaten or yoshi == null:
		return ""
	is_eaten = true
	visible = false
	set_deferred("monitoring", false)

	var reward: String = ""
	match berry_type:
		"yoshi_wings":
			if yoshi.has_method("set_yoshi_color"):
				yoshi.call("set_yoshi_color", "blue")
			reward = "coin_heaven_warp"
			if network_manager != null and network_manager.has_method("request_area_warp"):
				network_manager.call("request_area_warp", "sky_bridges", "default")
		"red":
			var count: int = int(yoshi.get_meta("red_berries", 0)) + 1
			yoshi.set_meta("red_berries", count)
			reward = "mushroom_bonus" if count % 10 == 0 else "berry_red"
		"pink":
			var count := int(yoshi.get_meta("pink_berries", 0)) + 1
			yoshi.set_meta("pink_berries", count)
			reward = "coin_cloud" if count % 2 == 0 else "berry_pink"
		"green":
			reward = "time_bonus_20"
	berry_eaten.emit(berry_type, reward)
	return reward

# ------------------------------------------------------------------ visuals

## Bright glossy berry / wings sprite stand-in, tinted per type.
func _build_visuals() -> void:
	_visual_root = Node2D.new()
	_visual_root.name = "Visuals"
	add_child(_visual_root)

	_body_visual = ColorRect.new()
	_body_visual.name = "Body"
	_body_visual.position = Vector2(-5.0, -5.0)
	_body_visual.size = Vector2(10.0, 10.0)
	_body_visual.color = _tint_for_type(berry_type)
	_visual_root.add_child(_body_visual)

	var shine := ColorRect.new()
	shine.name = "Shine"
	shine.position = Vector2(-3.0, -4.0)
	shine.size = Vector2(3.0, 3.0)
	shine.color = Color(1.0, 1.0, 1.0, 0.75)
	_visual_root.add_child(shine)

static func _tint_for_type(type: String) -> Color:
	match type:
		"red":
			return Color("#e83820")
		"pink":
			return Color("#f890b0")
		"green":
			return Color("#48d878")
		"yoshi_wings":
			return Color("#a8e0f8") # pale wing-blue with feather shine
	return Color("#c8c8c8")