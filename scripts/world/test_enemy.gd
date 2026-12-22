extends CharacterBody2D
class_name TestEnemy

## M09 — Stompable test enemy (retro Galoomba-style ground patrol).
## Host-authoritative contact resolution: falling players bounce and defeat it,
## side/underside contacts trigger the player's fast-respawn defeat flow.

# --- Physics constants ---
const PATROL_SPEED: float = 42.0
const GRAVITY: float = 1350.0
const MAX_FALL: float = 270.0
const STOMP_BOUNCE_VEL: float = -240.0
const SPIN_STOMP_BOUNCE_VEL: float = -290.0

# --- Signals ---
signal defeated(by_peer_id: int, spin_stomp: bool)
signal hurt_player(player: Node)

# --- State ---
var enemy_id: String = ""
var facing: int = -1
var is_defeated: bool = false
var spawn_origin: Vector2 = Vector2.ZERO

var _contact_area: Area2D = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 8  # Layer 4 (bit 8): Enemy
	collision_mask = 1 | 2  # World + OneWay

	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(14.0, 14.0)
	shape.shape = rect
	shape.position = Vector2(0.0, -7.0)  # origin at the feet
	add_child(shape)

	_build_visuals()

	_contact_area = Area2D.new()
	_contact_area.name = "ContactArea"
	_contact_area.collision_layer = 8   # Layer 4 (bit 8): Enemy
	_contact_area.collision_mask = 4    # Layer 3 (bit 4): Player
	var contact_shape := CollisionShape2D.new()
	var contact_rect := RectangleShape2D.new()
	contact_rect.size = Vector2(16.0, 16.0)
	contact_shape.shape = contact_rect
	contact_shape.position = Vector2(0.0, -8.0)
	_contact_area.add_child(contact_shape)
	_contact_area.body_entered.connect(_on_body_entered)
	add_child(_contact_area)

func _physics_process(delta: float) -> void:
	if is_defeated:
		return
	velocity.y += GRAVITY * delta
	if velocity.y > MAX_FALL:
		velocity.y = MAX_FALL
	velocity.x = PATROL_SPEED * float(facing)
	move_and_slide()
	if is_on_wall():
		facing = -facing

func _on_body_entered(body: Node2D) -> void:
	resolve_player_contact(body)

# ------------------------------------------------------------------ public API

## Resolves a player contact against this enemy. Returns "none", "stomped",
## "slide_defeated", or "hurt".
func resolve_player_contact(player: Node) -> String:
	if is_defeated or player == null:
		return "none"
	var body := player as Node2D
	if body == null:
		return "none"
	if bool(player.get("is_dead")) or float(player.get("invuln_timer")) > 0.0:
		return "none"

	# M21: Starman contact defeats the enemy without hurting the player.
	if bool(player.get("is_starman")):
		is_defeated = true
		visible = false
		set_deferred("collision_layer", 0)
		if _contact_area != null:
			_contact_area.set_deferred("monitoring", false)
		defeated.emit(int(player.get("peer_id")), false)
		return "star_defeated"

	# M11: slide-tackling the enemy defeats it harmlessly (no player hurt).
	if bool(player.get("is_sliding")):
		is_defeated = true
		visible = false
		set_deferred("collision_layer", 0)
		if _contact_area != null:
			_contact_area.set_deferred("monitoring", false)
		defeated.emit(int(player.get("peer_id")), false)
		return "slide_defeated"

	var p_vel: Vector2 = player.get("velocity")
	if p_vel.y > 0.0 and body.global_position.y <= global_position.y - 4.0:
		is_defeated = true
		visible = false
		set_deferred("collision_layer", 0)
		if _contact_area != null:
			_contact_area.set_deferred("monitoring", false)
		var spin := bool(player.get("is_spinning"))
		player.set("velocity", Vector2(p_vel.x, SPIN_STOMP_BOUNCE_VEL if spin else STOMP_BOUNCE_VEL))
		defeated.emit(int(player.get("peer_id")), spin)
		return "stomped"

	# M19: prefer the power-up damage flow (downgrade); fall back to instant
	# defeat for nodes without take_damage() (small Mario still gets defeated).
	if player.has_method("take_damage"):
		player.take_damage()
	elif player.has_method("trigger_defeat"):
		player.trigger_defeat()
	hurt_player.emit(player)
	return "hurt"

## Spawns one TestEnemy per anchor in the area node's layout_anchors["enemies"].
static func spawn_for_area(area_node: Node2D) -> Array:
	var spawned: Array = []
	var enemy_script := load("res://scripts/world/test_enemy.gd") as GDScript
	if enemy_script == null or not area_node.has_meta("layout_anchors"):
		return spawned
	var anchors: Dictionary = area_node.get_meta("layout_anchors")
	if not anchors.has("enemies"):
		return spawned
	var positions: Array = anchors["enemies"]
	for i in range(positions.size()):
		var pos: Vector2 = positions[i]
		var enemy := enemy_script.new() as CharacterBody2D
		if enemy == null:
			continue
		enemy.enemy_id = "%s_enemy_%d" % [str(area_node.name), i]
		enemy.spawn_origin = pos
		enemy.position = pos
		area_node.add_child(enemy)
		spawned.append(enemy)
	return spawned

# ------------------------------------------------------------------ visuals

func _build_visuals() -> void:
	var visuals := Node2D.new()
	visuals.name = "Visuals"
	add_child(visuals)

	# Chestnut body (retro Galoomba palette).
	var body_rect := ColorRect.new()
	body_rect.name = "Body"
	body_rect.position = Vector2(-7.0, -13.0)
	body_rect.size = Vector2(14.0, 10.0)
	body_rect.color = Color("#a05828")
	visuals.add_child(body_rect)

	var crown := ColorRect.new()
	crown.name = "Crown"
	crown.position = Vector2(-5.0, -15.0)
	crown.size = Vector2(10.0, 3.0)
	crown.color = Color("#a05828").darkened(0.2)
	visuals.add_child(crown)

	# Dark stubby feet.
	var foot_left := ColorRect.new()
	foot_left.name = "FootLeft"
	foot_left.position = Vector2(-7.0, -3.0)
	foot_left.size = Vector2(5.0, 3.0)
	foot_left.color = Color("#6b3a16")
	visuals.add_child(foot_left)

	var foot_right := ColorRect.new()
	foot_right.name = "FootRight"
	foot_right.position = Vector2(2.0, -3.0)
	foot_right.size = Vector2(5.0, 3.0)
	foot_right.color = Color("#6b3a16")
	visuals.add_child(foot_right)

	# Eyes (white with dark pupils).
	var eye_left := ColorRect.new()
	eye_left.name = "EyeLeft"
	eye_left.position = Vector2(-5.0, -10.0)
	eye_left.size = Vector2(3.0, 4.0)
	eye_left.color = Color("#f8f8f8")
	visuals.add_child(eye_left)

	var eye_right := ColorRect.new()
	eye_right.name = "EyeRight"
	eye_right.position = Vector2(2.0, -10.0)
	eye_right.size = Vector2(3.0, 4.0)
	eye_right.color = Color("#f8f8f8")
	visuals.add_child(eye_right)

	var pupil_left := ColorRect.new()
	pupil_left.name = "PupilLeft"
	pupil_left.position = Vector2(-5.0, -9.0)
	pupil_left.size = Vector2(1.5, 2.0)
	pupil_left.color = Color("#201818")
	visuals.add_child(pupil_left)

	var pupil_right := ColorRect.new()
	pupil_right.name = "PupilRight"
	pupil_right.position = Vector2(3.5, -9.0)
	pupil_right.size = Vector2(1.5, 2.0)
	pupil_right.color = Color("#201818")
	visuals.add_child(pupil_right)