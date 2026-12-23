extends "res://scripts/enemies/enemy_base.gd"
class_name Koopa

## M37 — Koopas 4 Colors, Beach Koopas & Paratroopas.
## Green walks off ledges, Red turns at ledges, Blue is fast (chases),
## Yellow hops when the player is nearby. Paratroopas (has_wings) strip
## their wings on the first stomp; shelled Koopas eject a kickable shell
## and become Beach (shell-less) Koopas on the next stomp.

signal shell_spawned(shell_node: Node, shell_color: String)
signal wings_lost()

const WALK_SPEED: float = 44.0
const HOP_VEL_Y: float = -210.0
const FLY_AMP: float = 48.0
const FLY_FREQ: float = 2.0

var koopa_color: String = "green"   # 'green' | 'red' | 'blue' | 'yellow'
var has_wings: bool = false         # Paratroopa!
var is_unshelled: bool = false      # Beach Koopa (shell-less)!
var _fly_time: float = 0.0

func _ready() -> void:
	enemy_type = "koopa_" + koopa_color
	super()
	var body := ColorRect.new()
	body.color = _tint_for(koopa_color)
	body.custom_minimum_size = Vector2(14.0, 14.0)
	body.size = Vector2(14.0, 14.0)
	body.position = Vector2(-7.0, -14.0)
	add_child(body)
	if has_wings:
		var wing := ColorRect.new()
		wing.color = Color.WHITE
		wing.custom_minimum_size = Vector2(6.0, 8.0)
		wing.size = Vector2(6.0, 8.0)
		wing.position = Vector2(-13.0, -20.0)
		add_child(wing)
		var wing2 := ColorRect.new()
		wing2.color = Color.WHITE
		wing2.custom_minimum_size = Vector2(6.0, 8.0)
		wing2.size = Vector2(6.0, 8.0)
		wing2.position = Vector2(7.0, -20.0)
		add_child(wing2)

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	if source == "stomp":
		if has_wings:
			# Classic SMW: stomping a Paratroopa strips its wings first!
			has_wings = false
			wings_lost.emit()
			return {"result": "wings_lost", "points": 100, "is_1up": false}
		if not is_unshelled:
			# Stomping a shelled Koopa ejects a kickable shell and leaves
			# behind a shell-less Beach Koopa.
			var carry_script: GDScript = load("res://scripts/world/carryable.gd")
			var shell: CharacterBody2D = carry_script.new()
			shell.item_type = "shell"
			shell.set_meta("shell_color", koopa_color + "_shell")
			if get_parent() != null:
				get_parent().add_child(shell)
				shell.global_position = global_position
			is_unshelled = true
			shell_spawned.emit(shell, koopa_color + "_shell")
			return {"result": "unshelled", "points": 100, "is_1up": false}
		# Already a Beach Koopa: the stomp defeats it outright.
	return super.apply_hit(source, by_peer_id, combo_index)

func step_koopa(delta: float, has_floor_ahead: bool = true) -> void:
	if is_defeated or not is_active:
		return
	if has_wings:
		if koopa_color == "red":
			# Red Paratroopas hover vertically in place (no gravity).
			_fly_time += delta
			global_position.y = spawn_origin.y + sin(_fly_time * FLY_FREQ) * FLY_AMP
			move_and_slide()
			return
		# Winged Koopas hop horizontally, flapping upward off the floor.
		if is_on_floor():
			velocity.y = HOP_VEL_Y
		else:
			velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
		_fly_time += delta
		velocity.x = WALK_SPEED * float(facing)
		move_and_slide()
		return
	# Red Koopas turn around at ledges instead of walking off them.
	if koopa_color == "red" and is_on_floor() and not has_floor_ahead:
		facing = -facing
	var spd: float = WALK_SPEED * (1.35 if koopa_color == "blue" else 1.0)
	velocity.x = spd * float(facing)
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
	move_and_slide()
	if is_on_wall():
		facing = -facing

func _tint_for(color: String) -> Color:
	match color:
		"red":
			return Color("#e0483c")
		"blue":
			return Color("#3b6fe7")
		"yellow":
			return Color("#e0d03c")
		_:
			return Color("#3aa63a")  # green