extends "res://scripts/enemies/enemy_base.gd"
class_name SpinyBeetle

## M39 — Spiny & Buzzy Beetle.
## 'spiny': spiky back, cannot be stomped (only spin/stomp-bounce or fire).
## 'buzzy': classic SMW fireproof shell; a normal stomp turns it into a
## kickable Carryable shell ('buzzy_shell'), just like Koopas.

signal shell_spawned(shell_node: Node, shell_color: String)

const WALK_SPEED: float = 44.0

var variant: String = "spiny"  # 'spiny' | 'buzzy'

func _ready() -> void:
	enemy_type = variant
	if variant == "buzzy":
		can_stomp = true
		fire_immune = true      # classic SMW fireproof Buzzy shell!
	else:
		can_stomp = false       # spikes! Stomping hurts the player.
		can_spin_stomp = true   # safe SMW spin bounce works on Spinies.
		fire_immune = false
	super()
	var body := ColorRect.new()
	body.color = Color("#28437c") if variant == "buzzy" else Color("#c83030")
	body.custom_minimum_size = Vector2(14.0, 12.0)
	body.size = Vector2(14.0, 12.0)
	body.position = Vector2(-7.0, -12.0)
	add_child(body)
	if variant == "spiny":
		for i in range(3):
			var spike := ColorRect.new()
			spike.color = Color("#f0e6d2")
			spike.custom_minimum_size = Vector2(3.0, 4.0)
			spike.size = Vector2(3.0, 4.0)
			spike.position = Vector2(-5.0 + float(i) * 4.0, -16.0)
			add_child(spike)

func apply_hit(source: String, by_peer_id: int = 1, combo_index: int = 0) -> Dictionary:
	if variant == "buzzy" and source == "stomp" and not is_defeated and can_be_hurt_by(source):
		# Classic SMW: stomping a Buzzy Beetle knocks it into a kickable shell.
		var carry_script: GDScript = load("res://scripts/world/carryable.gd")
		var shell: CharacterBody2D = carry_script.new()
		shell.item_type = "shell"
		shell.set_meta("shell_color", "buzzy_shell")
		if get_parent() != null:
			get_parent().add_child(shell)
			shell.global_position = global_position
		is_defeated = true
		visible = false
		set_deferred("collision_layer", 0)
		shell_spawned.emit(shell, "buzzy_shell")
		return {"result": "shelled", "points": 100, "is_1up": false}
	return super.apply_hit(source, by_peer_id, combo_index)

func step_patrol(delta: float) -> void:
	if is_defeated:
		return
	velocity.x = WALK_SPEED * float(facing)
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
	move_and_slide()
	if is_on_wall():
		facing = -facing