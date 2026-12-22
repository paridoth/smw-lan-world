extends SceneTree

## M31 headless test: midpoint tape gates (per-player checkpoints + small->super
## upgrade), goal posts (oscillating tape bar, height-based Bonus Stars, bonus
## game overflow) and WorldState exit unlocks. NOTE: --script runs lack global
## class names, so nodes are typed Node/Area2D/CharacterBody2D via load().

class MockPlayer extends CharacterBody2D:
	var peer_id: int = 1
	var power_state: String = "small"
	var respawn_pos: Vector2 = Vector2.ZERO
	func set_power_state(new_state: String) -> void:
		power_state = new_state

var _frame_count: int = 0
var _ran: bool = false # terminal guard (AGENTS.md headless-hang rule)

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle one frame before building/verifying.
func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	if _frame_count < 2:
		_frame_count += 1
		return false
	_ran = true
	_run_tests()
	return true

# ------------------------------------------------------------------ helpers

func _fail(reason: String) -> void:
	print("FAIL: M31 — ", reason)
	quit(1)

func _new_player(pid: int) -> CharacterBody2D:
	var player := MockPlayer.new() as CharacterBody2D
	player.set("peer_id", pid)
	return player

# ------------------------------------------------------------------ tests

func _run_tests() -> void:
	# --- WorldState (M31 exit unlock API).
	var ws: Node = (load("res://autoload/world_state.gd") as GDScript).new() as Node
	ws.name = "TestWorldState"
	root.add_child(ws)
	ws.call("reset_state")

	var unlocks: Array = []
	ws.connect("exit_unlocked", func(stage_id: String, exit_type: String, peer_id: int) -> void:
		unlocks.append([stage_id, exit_type, peer_id]))

	# --- MidpointGate: per-player checkpoint + small -> super tape upgrade.
	var gate_script: GDScript = load("res://scripts/world/midpoint_gate.gd") as GDScript
	var gate := Area2D.new()
	gate.name = "MidpointTapeGate"
	gate.set_script(gate_script)
	root.add_child(gate) # _ready runs on add
	gate.set("stage_id", "sunlit_plains")

	if int(gate.collision_layer) != 16 or int(gate.collision_mask) != 4:
		_fail("gate must be Interactable(16) vs Player(4)")
	if not bool(gate.monitoring):
		_fail("gate monitoring should be enabled")

	var player1 := _new_player(1)
	player1.name = "Player1"
	root.add_child(player1)
	player1.position = gate.position + Vector2(0.0, -16.0)

	if not bool(gate.call("activate_for_player", player1)):
		_fail("first activation by peer 1 must succeed")
	var respawn: Vector2 = player1.get("respawn_pos")
	if respawn != (gate as Node2D).global_position:
		_fail("player.respawn_pos should equal gate.global_position, got %s" % str(respawn))
	if String(player1.get("power_state")) != "super":
		_fail("tape must upgrade small -> super")

	# Per-player personal checkpoint: same peer again returns false.
	if bool(gate.call("activate_for_player", player1)):
		_fail("second activation by peer 1 should return false")

	# Peer 2 can still activate it (personal checkpoints).
	var player2 := _new_player(2)
	player2.name = "Player2"
	root.add_child(player2)
	if not bool(gate.call("activate_for_player", player2)):
		_fail("peer 2 must be able to activate the gate")

	# --- GoalPost: oscillating tape bar.
	var post_script: GDScript = load("res://scripts/world/goal_post.gd") as GDScript
	var post := Area2D.new()
	post.name = "GoalPost"
	post.set_script(post_script)
	root.add_child(post) # _ready runs on add (layer/mask/shape set here)
	post.set("stage_id", "sunlit_plains")
	if int(post.collision_layer) != 16 or int(post.collision_mask) != 4:
		_fail("goal post must be Interactable(16) vs Player(4)")

	var offset0: float = float(post.get("bar_offset_y"))
	post.call("step_bar", 0.1)
	var offset1: float = float(post.get("bar_offset_y"))
	if offset1 >= offset0 or offset1 < -128.0:
		_fail("tape bar must slide upward (toward -BAR_HEIGHT), got %s" % str(offset1))
	post.call("step_bar", 3.0) # slam to the top and bounce
	var dir_top: float = float(post.get("_bar_dir"))
	if dir_top <= 0.0:
		_fail("bar should reverse direction at the top")

	# --- Height-based Bonus Stars + exit unlock.
	var bottom_player := _new_player(1)
	bottom_player.name = "BottomPlayer"
	root.add_child(bottom_player)
	bottom_player.position = post.position + Vector2(0.0, 8.0) # near the bar bottom
	var res_bottom: Dictionary = post.call("cross_goal", bottom_player, ws)
	if res_bottom.is_empty():
		_fail("cross_goal should return a result dictionary")
	if int(res_bottom.get("stars", 99)) > 10:
		_fail("bottom grab must award <= 10 stars, got %s" % str(res_bottom.get("stars")))

	if not bool(ws.call("is_exit_unlocked", "sunlit_plains", "normal")):
		_fail("crossing the goal should unlock the normal exit")
	if int(ws.get("total_exits_count")) != 1:
		_fail("total_exits_count should be 1, got %d" % int(ws.get("total_exits_count")))
	if unlocks.size() != 1:
		_fail("exit_unlocked should emit exactly once")

	# Duplicate crossing by the same peer is a no-op (empty dict).
	var res_dup: Dictionary = post.call("cross_goal", bottom_player, ws)
	if not res_dup.is_empty():
		_fail("second cross by same peer should return {}")

	# Top-of-pole grab awards exactly 50 stars on a fresh post.
	var post2 := Area2D.new()
	post2.set_script(post_script)
	root.add_child(post2)
	var top_player := _new_player(7)
	root.add_child(top_player)
	top_player.position = post2.position + Vector2(0.0, -128.0) # bar at the very top
	var res_top: Dictionary = post2.call("cross_goal", top_player, ws)
	if int(res_top.get("stars", 0)) != 50:
		_fail("top-of-pole grab must award exactly 50 stars, got %s" % str(res_top.get("stars")))

	# --- Bonus game overflow: 60 existing + 50 new -> bonus game, 10 left.
	var post3 := Area2D.new()
	post3.set_script(post_script)
	root.add_child(post3)
	var rich_player := _new_player(9)
	rich_player.name = "BonusGamePlayer"
	rich_player.set_meta("bonus_stars", 60)
	root.add_child(rich_player)
	rich_player.position = post3.position + Vector2(0.0, -128.0) # top grab (50 stars)
	var res_bg: Dictionary = post3.call("cross_goal", rich_player, ws)
	if bool(res_bg.get("bonus_game", false)) != true:
		_fail("60 + 50 stars must trigger the bonus game")
	if int(rich_player.get_meta("bonus_stars", -1)) != 10:
		_fail("bonus game should consume 100 stars, leaving 10 (got %d)" % int(rich_player.get_meta("bonus_stars")))

	for node in [gate, post, post2, post3, player1, player2, bottom_player, top_player, rich_player]:
		root.remove_child(node)
		node.free()
	ws.free()

	print("PASS: M31")
	quit(0)