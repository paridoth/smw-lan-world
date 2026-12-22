extends StaticBody2D
class_name TurnBlock

## M27 — Classic SMW yellow rotating turn block.
## Solid on touch; a hit from below makes it spin (pass-through) for
## SPIN_DURATION, after which it solidifies again. A spin-jump hit on a
## fresh block shatters it outright (SMW breakable variant).

signal started_spinning()
signal stopped_spinning()
signal shattered(peer_id: int)

const SPIN_DURATION: float = 3.2

var state: String = "solid"  # 'solid', 'spinning', 'shattered'
var spin_timer: float = 0.0

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 1  # Layer 1: World
	collision_mask = 0

	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(16.0, 16.0)
	shape.shape = rect
	add_child(shape)

	_build_visuals()

func _build_visuals() -> void:
	# Yellow SMW turn block with eyes.
	var body := ColorRect.new()
	body.name = "TurnBlockVisual"
	body.position = Vector2(-8.0, -8.0)
	body.size = Vector2(16.0, 16.0)
	body.color = Color("#f8d838")
	add_child(body)

	var outline := ColorRect.new()
	outline.color = Color("#a08000")
	outline.position = Vector2(-8.0, 6.0)
	outline.size = Vector2(16.0, 2.0)
	body.add_child(outline)

	for side in [-5.0, 3.0]:
		var eye := ColorRect.new()
		eye.color = Color("#ffffff")
		eye.position = Vector2(side, -4.0)
		eye.size = Vector2(3.0, 4.0)
		body.add_child(eye)

		var pupil := ColorRect.new()
		pupil.color = Color("#202020")
		pupil.position = Vector2(side + 1.0, -3.0)
		pupil.size = Vector2(2.0, 2.0)
		body.add_child(pupil)

# ------------------------------------------------------------------ public API

## Bumps the block on behalf of peer_id. Returns true when it starts spinning.
func hit_from_below(_peer_id: int) -> bool:
	if state != "solid":
		return false
	state = "spinning"
	spin_timer = SPIN_DURATION
	collision_layer = 0  # pass-through while spinning
	started_spinning.emit()
	return true

## Spin-jump hit on a fresh (solid) breakable block shatters it.
func hit_by_spin_jump(_peer_id: int, can_break: bool) -> bool:
	if state != "solid" or not can_break:
		return false
	state = "shattered"
	collision_layer = 0
	visible = false
	shattered.emit(_peer_id)
	return true

func step_turn_block(delta: float) -> void:
	if state == "spinning":
		spin_timer -= delta
		if spin_timer <= 0.0:
			state = "solid"
			collision_layer = 1
			stopped_spinning.emit()

# ------------------------------------------------------------------ frame hook

func _physics_process(_delta: float) -> void:
	step_turn_block(_delta)