extends SceneTree

## M18 headless test: co-op bubble respawn & partner assist.
## Verifies: defeat with a nearby living teammate produces an immediate bubble,
## stepping the bubble floats toward the rescuer and auto-pops on contact
## (revive + invulnerability), and rule-disabled / different-area cases fall
## back to the normal timed respawn.

const STEP: float = 1.0 / 60.0

var _ran: bool = false
var _frame_count: int = 0
var _ok: bool = true

# Signal bookkeeping
var _entered_bubble: bool = false
var _popped_bubble: bool = false
var _popped_by: int = -1

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle before building/verifying.
func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	_frame_count += 1
	if _frame_count < 2:
		return false
	_ran = true
	_run_tests()
	return true

func _fail(message: String) -> void:
	print("FAIL: M18 — ", message)
	_ok = false

func _check(condition: bool, message: String) -> void:
	if not condition:
		_fail(message)

func _spawn_player(script: GDScript, pid: int, name: String, pos: Vector2, area_id: String) -> CharacterBody2D:
	var player := script.new() as CharacterBody2D
	player.name = "TestPlayer_%d" % pid
	root.add_child(player)
	# Non-local so the player's own _physics_process stays idle in headless tests.
	player.configure(pid, name, Color("#e73b2f"), false, area_id)
	player.global_position = pos
	if pid == 1:
		player.respawn_pos = pos
	return player

func _run_tests() -> void:
	var player_script := load("res://scripts/player/player.gd") as GDScript

	# --- Scenario 1 & 2: bubble rescue in hub_meadow (P2 alive at (320, 448)) ---
	var p1 := _spawn_player(player_script, 1, "P1", Vector2(160.0, 448.0), "hub_meadow")
	var p2 := _spawn_player(player_script, 2, "P2", Vector2(320.0, 448.0), "hub_meadow")

	p1.entered_bubble.connect(func(_pid: int) -> void: _entered_bubble = true)
	p1.popped_bubble.connect(func(pid: int, by: int) -> void: _popped_bubble = true; _popped_by = by)

	var result := String(p1.trigger_defeat_with_coop([p2], {"coop_assist_respawn": true}))
	_check(result == "bubble", "expected coop defeat to return 'bubble', got '%s'" % result)
	_check(p1.is_in_bubble, "P1 should be in a bubble right after defeat")
	_check(_entered_bubble, "entered_bubble signal should fire on bubble entry")

	# --- Scenario 2: stepping the bubble floats toward P2 and auto-pops ---
	var start_dist := p1.global_position.distance_to(p2.global_position)
	var rescued_by := 0
	for i in range(600): # generous cap; float speed covers 160px well under BUBBLE_MAX_DURATION
		rescued_by = p1.step_bubble(STEP, [p2])
		if rescued_by != 0:
			break
	_check(rescued_by == 2, "bubble should pop on reaching P2 (peer id 2), got %d" % rescued_by)
	_check(p1.global_position.distance_to(p2.global_position) < start_dist, "bubble should float toward the rescuer")
	_check(not p1.is_in_bubble, "P1 should no longer be bubbled after the rescue pop")
	_check(p1.invuln_timer > 0.0, "rescued P1 should gain respawn invulnerability")
	_check(_popped_bubble and _popped_by == 2, "popped_bubble should fire with popped_by_peer_id == 2")

	# --- Scenario 3a: coop rule disabled -> normal timed respawn ---
	var p3 := _spawn_player(player_script, 3, "P3", Vector2(160.0, 448.0), "hub_meadow")
	var p4 := _spawn_player(player_script, 4, "P4", Vector2(320.0, 448.0), "hub_meadow")
	var result_off := String(p3.trigger_defeat_with_coop([p4], {"coop_assist_respawn": false}))
	_check(result_off == "respawn", "rule-disabled defeat should return 'respawn', got '%s'" % result_off)
	_check(p3.is_dead and not p3.is_in_bubble, "rule-disabled P3 stays dead on the normal respawn path")

	# --- Scenario 3b: teammate in a different area -> normal timed respawn ---
	var p5 := _spawn_player(player_script, 5, "P5", Vector2(160.0, 448.0), "hub_meadow")
	var p6 := _spawn_player(player_script, 6, "P6", Vector2(320.0, 448.0), "sunlit_plains")
	var result_far := String(p5.trigger_defeat_with_coop([p6], {"coop_assist_respawn": true}))
	_check(result_far == "respawn", "far-away teammate defeat should return 'respawn', got '%s'" % result_far)
	_check(p5.is_dead and not p5.is_in_bubble, "P5 stays dead when no teammate shares the area")

	for node in [p1, p2, p3, p4, p5, p6]:
		node.free()

	print("PASS: M18" if _ok else "FAILURES IN M18")
	quit(0 if _ok else 1)