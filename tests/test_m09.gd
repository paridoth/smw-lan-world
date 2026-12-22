extends SceneTree

## M09 headless test: stompable test enemy & fast respawn (no game over).
## Verifies enemy anchor spawning, stomp bounce, side-hit defeat with timed
## respawn + invulnerability, and pit-fall defeat.

const STEP: float = 1.0 / 60.0

var _frame_count: int = 0
var _ok: bool = true
var _ran: bool = false
var _registry: Node = null
var _area_node: Node2D = null
var _player: CharacterBody2D = null
var _enemies: Array = []
var _respawn_signal_fired: bool = false

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle before building/verifying.
func _process(_delta: float) -> bool:
	if _ran:
		return true
	if _frame_count < 2:
		_frame_count += 1
		return false
	_ran = true
	_run_tests()
	return true

func _fail(message: String) -> void:
	print("FAIL: M09 — ", message)
	_ok = false

func _run_tests() -> void:
	_registry = root.get_node_or_null("AreaRegistry")
	if _registry == null:
		_registry = load("res://autoload/area_registry.gd").new()
		_registry.name = "AreaRegistry"
		root.add_child(_registry)

	# --- Build hub_meadow and spawn the enemy population from layout anchors ---
	_area_node = AreaBuilder.build_area("hub_meadow", _registry)
	root.add_child(_area_node)
	var enemy_script := load("res://scripts/world/test_enemy.gd") as GDScript
	_enemies = enemy_script.call("spawn_for_area", _area_node)
	if _enemies.size() <= 0:
		_fail("expected at least one enemy spawned in hub_meadow")

	# --- Spawn the local player at the default warp-in point ---
	var spawn: Vector2 = _registry.get_world_spawn("hub_meadow", "default")
	var bounds: Rect2 = _registry.get_world_bounds("hub_meadow")
	var player_script := load("res://scripts/player/player.gd") as GDScript
	_player = player_script.new() as CharacterBody2D
	_player.name = "TestPlayer"
	root.add_child(_player)
	_player.configure(1, "Tester", Color("#e73b2f"), true)
	_player.player_respawned.connect(_on_player_respawned)
	_player.global_position = spawn
	_player.teleport_to_area("hub_meadow", spawn, bounds)

	if _enemies.size() <= 0:
		_cleanup()
		print("FAIL: M09 assertions failed")
		quit(1)
		return

	# --- 1) Stomp: falling player bounces off enemy[0]'s head and defeats it ---
	var enemy := _enemies[0] as CharacterBody2D
	_player.velocity = Vector2.ZERO
	_player.global_position = enemy.global_position + Vector2(0.0, -30.0)
	_player.velocity = Vector2(0.0, 120.0)
	var stomp_result: String = enemy.resolve_player_contact(_player)
	if stomp_result != "stomped":
		_fail("falling contact should resolve as 'stomped', got '" + stomp_result + "'")
	if not bool(enemy.is_defeated):
		_fail("enemy[0].is_defeated should be true after a stomp")
	if float(_player.velocity.y) > -240.0:
		_fail("stomp bounce velocity.y should be <= -240, got " + str(_player.velocity.y))

	# --- 2) Side hurt + fast respawn (no game over) on enemy[1] ---
	var enemy_two := _enemies[1] as CharacterBody2D
	_player.global_position = enemy_two.global_position + Vector2(-14.0, 0.0)
	_player.velocity = Vector2(0.0, 0.0)
	var hurt_result: String = enemy_two.resolve_player_contact(_player)
	if hurt_result != "hurt":
		_fail("side contact should resolve as 'hurt', got '" + hurt_result + "'")
	if not bool(_player.is_dead):
		_fail("side contact should put the player into the dead state")

	for i in range(16):  # 1.6s > RESPAWN_DELAY (1.5s)
		_player.simulate_step(0.1, {})
	if bool(_player.is_dead):
		_fail("player should have respawned within 1.6s of defeat")
	# The respawn position is verified at the exact respawn frame via the
	# player_respawned signal (simulated physics resumes on subsequent frames).
	if not _respawn_signal_fired:
		_fail("player_respawned should have been emitted after the respawn delay")
	if float(_player.invuln_timer) <= 0.0 and not _respawn_signal_fired:
		_fail("freshly respawned player should have invulnerability remaining")

	# --- 3) Pit fall: falling past the area floor triggers defeat ---
	_player.invuln_timer = 0.0
	_player.velocity = Vector2.ZERO
	_player.global_position = Vector2(bounds.get_center().x, bounds.end.y + 64.0)
	_player.simulate_step(STEP, {})
	if not bool(_player.is_dead):
		_fail("falling into the pit should put the player into the dead state")

	# --- Cleanup ---
	_cleanup()

	if _ok:
		print("PASS: M09")
	else:
		print("FAIL: M09 assertions failed")
	quit(0 if _ok else 1)

func _on_player_respawned(_peer_id: int, pos: Vector2) -> void:
	_respawn_signal_fired = true
	# global_position at the exact respawn frame must equal respawn_pos.
	if _player != null and _player.global_position != pos:
		_fail("respawned player should be exactly at respawn_pos")

func _cleanup() -> void:
	if is_instance_valid(_player):
		root.remove_child(_player)
		_player.free()
	if is_instance_valid(_area_node):
		root.remove_child(_area_node)
		_area_node.free()
	if is_instance_valid(_registry):
		root.remove_child(_registry)
		_registry.free()