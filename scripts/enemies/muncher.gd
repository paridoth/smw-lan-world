extends "res://scripts/enemies/enemy_base.gd"
class_name Muncher

func _ready() -> void:
	enemy_type = "muncher"
	can_stomp = false
	can_spin_stomp = false
	fire_immune = true
	cape_immune = true
	shell_immune = true
	star_immune = true
	yoshi_edible = false
	super()
	collision_layer = 32  # Hazard layer!
	var body := ColorRect.new()
	body.color = Color.BLACK
	body.custom_minimum_size = Vector2(16.0, 16.0)
	body.size = Vector2(16.0, 16.0)
	body.position = Vector2(-8.0, -16.0)
	add_child(body)
	var mouth := ColorRect.new()
	mouth.color = Color("#3a3a3a")
	mouth.custom_minimum_size = Vector2(10.0, 4.0)
	mouth.size = Vector2(10.0, 4.0)
	mouth.position = Vector2(-5.0, -10.0)
	add_child(mouth)