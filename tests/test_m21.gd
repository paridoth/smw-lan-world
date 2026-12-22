extends SceneTree

## M21 headless test: Super Mushroom / Fire Flower / Starman power-ups plus the
## Fireball projectile. Verifies mushroom wall-reversal walking, starman floor
## bouncing, fire-form 2-fireball cap with bounce/wall expiry/enemy defeat, and
## that Starman negates damage while defeating enemies on contact.

const STEP: float = 1.0 / 60.0

var _frame_count: int = 0
var _ran: bool = false
var _ok: bool = true
var _created: Array = []          # nodes to clean up
var _collected_events: Array[String] = []

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle before building/verifying.
func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	if _frame_count < 2:
		_frame_count += 1
		return false
	_ran = true
	_run_tests()
	return true

func _fail(message: String) -> void:
	print("FAIL: M21 — ", message)
	_ok = false

func _on_collected(peer_id: int, item: String) -> void:
	_collected_events.append(str(peer_id) + ":" + item)

func _add(node: Node) -> Node:
	root.add_child(node)
	_created.append(node)
	return node

func _make_static(layer: int, pos: Vector2, size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = layer
	body.position = pos
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	body.add_child(shape)
	_add(body)
	return body

func _run_tests() -> void:
	var player_script := load("res://scripts/player/player.gd") as GDScript
	var pickup_script := load("res://scripts/world/powerup_pickup.gd") as GDScript
	var fireball_script := load("res://scripts/world/fireball.gd") as GDScript
	var enemy_script := load("res://scripts/world/test_enemy.gd") as GDScript
	if player_script == null or pickup_script == null or fireball_script == null or enemy_script == null:
		_fail("could not load M21 scripts")
		quit(1)
		return

	# Shared arena: ground spanning x -300..300 (top surface at y = 0), wall at x ~ 150.
	_make_static(1, Vector2(0.0, 16.0), Vector2(640.0, 32.0))   # floor
	_make_static(1, Vector2(150.0, -48.0), Vector2(8.0, 96.0))  # wall (face at x = 146)

	# --- 1) Mushroom walks horizontally and reverses on a wall ---
	var mushroom := pickup_script.new() as CharacterBody2D
	mushroom.item_id = "mushroom"
	mushroom.move_dir = 1
	mushroom.position = Vector2(-80.0, -4.0)
	_add(mushroom)
	for i in range(30):
		mushroom.call("step_powerup", STEP)
	if mushroom.is_on_floor() and mushroom.global_position.x <= -80.0 + 5.0:
		_fail("mushroom should walk right along the floor")
	var turned := false
	var x_at_turn := 0.0
	for i in range(900):
		mushroom.call("step_powerup", STEP)
		if int(mushroom.get("move_dir")) == -1:
			turned = true
			x_at_turn = mushroom.global_position.x
			break
	if not turned:
		_fail("mushroom never reversed at the wall")
	else:
		for i in range(30):
			mushroom.call("step_powerup", STEP)
		if mushroom.global_position.x >= x_at_turn - 5.0:
			_fail("reversed mushroom should move left after the wall hit")

	# --- 2) Starman pickup bounces on the floor ---
	var star := pickup_script.new() as CharacterBody2D
	star.item_id = "starman"
	star.position = Vector2(-240.0, -4.0)
	_add(star)
	var bounced := false
	for i in range(180):
		star.call("step_powerup", STEP)
		if (star.get("velocity") as Vector2).y <= -200.0:
			bounced = true
			break
	if not bounced:
		_fail("starman should bounce (velocity.y ~ STAR_BOUNCE_VEL) on floor hits")

	# --- 3) Fire form shoots capped fireballs; bounce, enemy defeat, wall expiry ---
	var player := player_script.new() as CharacterBody2D
	player.name = "M21TestPlayer"
	player.configure(7, "Tester", Color("#e73b2f"), true)
	_add(player)
	player.set_power_state("fire")
	player.global_position = Vector2(-40.0, -80.0)

	var fb1: Node = player.call("shoot_fireball", root)
	var fb2: Node = player.call("shoot_fireball", root)
	var fb3: Node = player.call("shoot_fireball", root)
	if fb1 == null or fb2 == null:
		_fail("fire form should be able to shoot 2 active fireballs")
	elif fb3 != null:
		_fail("3rd shot should be refused while 2 fireballs are active (MAX_ACTIVE_FIREBALLS)")

	# Fireball bounces on the floor.
	if fb1 != null:
		fb1.global_position = Vector2(-150.0, -40.0)
		var fired_bounce := false
		for i in range(90):
			fb1.call("step_fireball", STEP)
			if (fb1.get("velocity") as Vector2).y <= -150.0:
				fired_bounce = true
				break
		if not fired_bounce:
			_fail("fireball should bounce off the floor")

	# Fireball defeats a TestEnemy on contact (resolve_enemy_hit).
	var enemy := enemy_script.new() as CharacterBody2D
	enemy.enemy_id = "m21_fireball_target"
	enemy.position = Vector2(-60.0, 0.0)
	_add(enemy)
	var hit_events: Array[int] = []
	fb2.hit_enemy.connect(func(_e: Node, owner: int) -> void: hit_events.append(owner))
	if fb2 != null:
		fb2.global_position = Vector2(-66.0, -4.0)  # overlapping the enemy
		var defeated_by_fireball: bool = fb2.call("resolve_enemy_hit", enemy)
		if not defeated_by_fireball or not bool(enemy.get("is_defeated")):
			_fail("fireball should defeat the enemy on contact")
		if hit_events.size() != 1 or int(hit_events[0]) != 7:
			_fail("hit_enemy signal should fire once with owner_peer_id 7")
		if bool(fb2.get("is_active")):
			_fail("fireball should expire after defeating an enemy")

	# Fireball expires on a wall hit.
	if fb1 != null:
		fb1.global_position = Vector2(60.0, -4.0)
		fb1.set("facing", 1)
		var expired_on_wall := false
		for i in range(300):
			fb1.call("step_fireball", STEP)
			if not bool(fb1.get("is_active")):
				expired_on_wall = true
				break
		if not expired_on_wall:
			_fail("fireball should expire when hitting a wall")

	# --- 4) Mushroom collection upgrades + Starman invincibility flow ---
	var mushroom2 := pickup_script.new() as CharacterBody2D
	mushroom2.item_id = "mushroom"
	mushroom2.position = Vector2(300.0, -500.0)  # parked away from the player
	_add(mushroom2)
	mushroom2.collected.connect(_on_collected)

	var small := player_script.new() as CharacterBody2D
	small.configure(8, "SmallTester", Color("#3c7de7"), true)
	_add(small)
	if not bool(mushroom2.call("collect_by_player", small)):
		_fail("collect_by_player should return true for a fresh pickup")
	if String(small.get("power_state")) != "super":
		_fail("collecting a mushroom as small Mario should equip 'super'")
	if _collected_events.size() != 1 or _collected_events[0] != "8:mushroom":
		_fail("collected signal should emit once with '8:mushroom'")

	var star2 := pickup_script.new() as CharacterBody2D
	star2.item_id = "starman"
	star2.position = Vector2(320.0, -500.0)
	_add(star2)
	if not bool(star2.call("collect_by_player", small)) or not bool(small.get("is_starman")):
		_fail("collecting the starman pickup should set is_starman == true")
	if String(small.take_damage()) != "ignored":
		_fail("starman take_damage() should return 'ignored', got '" + String(small.take_damage()) + "'")

	var enemy2 := enemy_script.new() as CharacterBody2D
	enemy2.enemy_id = "m21_star_target"
	enemy2.position = small.global_position
	_add(enemy2)
	var contact_result: String = enemy2.call("resolve_player_contact", small)
	if contact_result != "star_defeated":
		_fail("starman should return 'star_defeated' on enemy contact, got '" + contact_result + "'")
	if not bool(enemy2.get("is_defeated")):
		_fail("starman enemy contact should defeat the enemy")
	if bool(small.get("is_dead")) or float(small.get("invuln_timer")) > 0.0 \
			or String(small.get("power_state")) != "super":
		_fail("starman enemy contact must not hurt the player")

	# --- Cleanup ---
	for node in _created:
		if is_instance_valid(node):
			root.remove_child(node)
			node.free()

	if _ok:
		print("PASS: M21")
	else:
		print("FAIL: M21 assertions failed")
	quit(0 if _ok else 1)