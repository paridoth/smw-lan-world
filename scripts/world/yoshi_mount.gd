extends CharacterBody2D
class_name YoshiMount

## M23 — Yoshi Mount Core: ride, tongue grab/swallow/spit, damage-flee,
## and shell-swallow timing (classic SMW Yoshi behavior).
## Node origin sits at the FEET (like Player/TestEnemy), so riders can
## share coordinates cleanly.

# --- Signals ---
signal mounted(rider_peer_id: int)
signal dismounted(rider_peer_id: int)
signal tongue_ate(item_kind: String)
signal spat_item(item_kind: String, launch_vel: Vector2)
signal started_fleeing()

# --- Constants ---
const TONGUE_RANGE: float = 52.0
const TONGUE_COOLDOWN: float = 0.35
const FLEE_SPEED: float = 115.0
const GRAVITY: float = 1350.0
const DISMOUNT_JUMP_VEL: float = -265.0
const MOUTH_SWALLOW_TIME: float = 4.0
# Mirrors Player.DAMAGE_INVULN (granted when Yoshi absorbs a hit).
const RIDER_DAMAGE_INVULN: float = 1.6

# --- State ---
var yoshi_color: String = "green"   # 'green', 'red', 'blue', 'yellow'
var rider: Node = null
var rider_peer_id: int = 0
var state: String = "idle"          # 'idle', 'ridden', 'fleeing'
var facing: int = 1                 # 1 right, -1 left
# '', 'enemy', 'green_shell', 'red_shell', 'blue_shell', 'yellow_shell', 'berry'
var mouth_contents: String = ""

var _tongue_cooldown: float = 0.0
var _mouth_timer: float = 0.0

var _body_visual: ColorRect = null

# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	collision_layer = 16 # Layer 5 (bit 16): Interactable
	collision_mask = 1 | 2 # World + OneWay

	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(18.0, 22.0)
	shape.shape = rect
	shape.position = Vector2(0.0, -11.0) # origin at the feet
	add_child(shape)

	_build_visuals()

# ------------------------------------------------------------------ public API

## A player hops onto Yoshi's back. Returns false if already ridden or null.
func mount_player(player: Node) -> bool:
	if state == "ridden" or player == null:
		return false
	rider = player
	rider_peer_id = int(player.get("peer_id"))
	state = "ridden"
	velocity = Vector2.ZERO
	if player.has_method("set_mounted_yoshi"):
		player.call("set_mounted_yoshi", self)
	mounted.emit(rider_peer_id)
	return true

## Releases the rider. jump_off => classic SMW dismount hop (upward velocity).
func dismount_player(jump_off: bool = true) -> void:
	if state != "ridden" or rider == null:
		return
	var prev_rider := rider
	var prev_id := rider_peer_id
	rider = null
	rider_peer_id = 0
	state = "idle"
	if prev_rider.has_method("set_mounted_yoshi"):
		prev_rider.call("set_mounted_yoshi", null)
	if jump_off:
		var v: Vector2 = prev_rider.get("velocity")
		prev_rider.set("velocity", Vector2(v.x, DISMOUNT_JUMP_VEL))
	dismounted.emit(prev_id)

## Rider took damage while mounted: Yoshi absorbs the hit (rider keeps its
## power state, gains invulnerability), flips around, and flees!
func trigger_damage_flee() -> void:
	if rider == null or state != "ridden":
		return
	rider.set("invuln_timer", RIDER_DAMAGE_INVULN) # absorb: no downgrade/defeat
	dismount_player(false)
	state = "fleeing"
	facing = -facing
	started_fleeing.emit()

## Yoshi tongue attack. Scans `targets` for a live enemy or a shell in front
## within TONGUE_RANGE. Returns the swallowed kind ('enemy', '<color>_shell')
## or '' when nothing was grabbed / on cooldown / mouth already full.
func try_tongue_grab(targets: Array) -> String:
	if _tongue_cooldown > 0.0 or mouth_contents != "":
		return ""
	_tongue_cooldown = TONGUE_COOLDOWN
	var my_pos: Vector2 = global_position
	for t in targets:
		var node := t as Node2D
		if node == null:
			continue
		var offset: Vector2 = node.global_position - my_pos
		var dx := offset.x * float(facing) # forward-positive distance along facing
		if dx < 0.0 or dx > TONGUE_RANGE or absf(offset.y) > 24.0:
			continue
		if node.get("is_defeated") != null and not bool(node.get("is_defeated")) \
				and node.get("item_type") == null:
			# Live enemy (TestEnemy-style): defeat it, swallow it instantly.
			node.set("is_defeated", true)
			node.visible = false
			if node.has_signal("defeated"):
				node.defeated.emit(rider_peer_id, false)
			mouth_contents = "" # swallowed whole — no shell left behind
			tongue_ate.emit("enemy")
			return "enemy"
		elif str(node.get("item_type")) == "shell":
			# Carryable Koopa shell: consume it into the mouth (timed swallow).
			node.visible = false
			var color_meta := str(node.get_meta("shell_color", "green_shell")) if node.has_meta("shell_color") else "green_shell"
			mouth_contents = color_meta
			_mouth_timer = MOUTH_SWALLOW_TIME
			tongue_ate.emit(mouth_contents)
			return mouth_contents
	return ""

## Fires the swallowed item forward. Returns the spat kind, or '' if empty.
func spit_mouth_item() -> String:
	if mouth_contents == "":
		return ""
	var spat := mouth_contents
	mouth_contents = ""
	_mouth_timer = 0.0
	var vel := Vector2(float(facing) * 230.0, -40.0)
	spat_item.emit(spat, vel)
	return spat

## Per-frame Yoshi logic: cooldown/mouth timers, rider follow, flee run,
## and idle gravity. Called by the world loop (tests drive it directly).
func step_yoshi(delta: float) -> void:
	_tongue_cooldown = maxf(0.0, _tongue_cooldown - delta)
	if mouth_contents != "":
		_mouth_timer -= delta
		if _mouth_timer <= 0.0:
			mouth_contents = "" # swallowed down the hatch!
	if state == "ridden" and rider != null:
		global_position = (rider as Node2D).global_position
		facing = int(rider.get("facing"))
		return
	if state == "fleeing":
		velocity.x = float(facing) * FLEE_SPEED
		velocity.y = minf(velocity.y + GRAVITY * delta, 270.0)
		move_and_slide()
		if is_on_wall():
			facing = -facing
	else: # 'idle'
		velocity.x = 0.0
		velocity.y = minf(velocity.y + GRAVITY * delta, 270.0)
		move_and_slide()

# ------------------------------------------------------------------ visuals

## Crisp retro Yoshi palette: tinted body, white belly, red saddle.
func _build_visuals() -> void:
	var tint := Color("#48c838") # green (default)
	match yoshi_color:
		"red":
			tint = Color("#e03830")
		"blue":
			tint = Color("#3878e8")
		"yellow":
			tint = Color("#f0d028")

	var visuals := Node2D.new()
	visuals.name = "Visuals"
	add_child(visuals)

	_body_visual = ColorRect.new()
	_body_visual.name = "Body"
	_body_visual.position = Vector2(-9.0, -22.0)
	_body_visual.size = Vector2(18.0, 22.0)
	_body_visual.color = tint
	visuals.add_child(_body_visual)

	var belly := ColorRect.new()
	belly.name = "Belly"
	belly.position = Vector2(-4.0, -12.0)
	belly.size = Vector2(9.0, 10.0)
	belly.color = Color("#f8f8f8")
	visuals.add_child(belly)

	var saddle := ColorRect.new()
	saddle.name = "Saddle"
	saddle.position = Vector2(-7.0, -20.0)
	saddle.size = Vector2(14.0, 4.0)
	saddle.color = Color("#d82800") # red saddle
	visuals.add_child(saddle)