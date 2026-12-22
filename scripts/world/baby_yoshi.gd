extends "res://scripts/world/carryable.gd"
class_name BabyYoshi

## M25 — Baby Yoshi: a portable (Carryable) baby that hatches into a full
## adult YoshiMount once fed FEEDS_TO_GROW berries. Classic SMW behavior:
## carry it around, feed berries, and it grows out of your hands into a
## rideable mount at the exact spot where you stood it.

signal grew_to_adult(adult_yoshi: Node, yoshi_color: String)
signal fed(eaten_count: int, required_count: int)

const FEEDS_TO_GROW: int = 5

var yoshi_color: String = "blue" # 'green', 'red', 'blue', 'yellow'
var eaten_count: int = 0
var is_grown: bool = false

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	item_type = "baby_yoshi"
	slides_on_kick = false
	super()
	_recolor_baby()

# ------------------------------------------------------------------ public API

## Feed this baby Yoshi. Returns the adult YoshiMount once it grows,
## otherwise null (including when already grown).
func feed(amount: int = 1, spawn_parent: Node = null) -> Node:
	if is_grown:
		return null
	eaten_count += amount
	fed.emit(eaten_count, FEEDS_TO_GROW)
	if eaten_count >= FEEDS_TO_GROW:
		is_grown = true
		visible = false
		set_deferred("collision_layer", 0)
		var yoshi_script := load("res://scripts/world/yoshi_mount.gd") as GDScript
		var adult := yoshi_script.new() as CharacterBody2D
		adult.set("yoshi_color", yoshi_color)
		adult.global_position = global_position
		var parent: Node = spawn_parent if spawn_parent != null else get_parent()
		parent.add_child(adult)
		grew_to_adult.emit(adult, yoshi_color)
		return adult
	return null

# ------------------------------------------------------------------ visuals

## Cute compact baby silhouette: small tinted body + white belly patch.
func _recolor_baby() -> void:
	if _body_visual != null:
		_body_visual.size = Vector2(12.0, 14.0)
		_body_visual.position = Vector2(-6.0, -14.0)
		_body_visual.color = _tint_for_baby(yoshi_color)
		if _visual_root != null and _visual_root.get_child_count() < 2:
			var belly := ColorRect.new()
			belly.name = "Belly"
			belly.position = Vector2(-3.0, -9.0)
			belly.size = Vector2(6.0, 7.0)
			belly.color = Color("#f8f8f8")
			_visual_root.add_child(belly)

static func _tint_for_baby(color_name: String) -> Color:
	match color_name:
		"red":
			return Color("#e03830")
		"blue":
			return Color("#3878e8")
		"yellow":
			return Color("#f0d028")
	return Color("#48c838") # green (default)