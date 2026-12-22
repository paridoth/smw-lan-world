extends SceneTree

## M32 headless test: golden KeyItem (Carryable subclass) + KeyholeExit secret
## exits (key consumption, WorldState 'secret' unlock, warp request). NOTE:
## --script runs lack global class names, so nodes are typed Node/Area2D/
## CharacterBody2D via load().

class MockPlayer extends CharacterBody2D:
	var peer_id: int = 1
	var carried_item: Node = null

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
	print("FAIL: M32 — ", reason)
	quit(1)

# ------------------------------------------------------------------ tests

func _run_tests() -> void:
	var carryable_script: GDScript = load("res://scripts/world/carryable.gd") as GDScript # base class check below
	var key_script: GDScript = load("res://scripts/world/key_item.gd") as GDScript
	var keyhole_script: GDScript = load("res://scripts/world/keyhole_exit.gd") as GDScript
	var stub_script: GDScript = load("res://tests/stub_network_manager.gd") as GDScript

	# --- WorldState for exit-unlock bookkeeping.
	var ws: Node = (load("res://autoload/world_state.gd") as GDScript).new() as Node
	ws.name = "TestWorldState"
	root.add_child(ws)
	ws.call("reset_state")

	# --- Stub NetworkManager records warp requests.
	var stub_net: Node = stub_script.new() as Node
	stub_net.name = "StubNet"
	root.add_child(stub_net)

	# --- KeyItem is a Carryable that can be picked up by the player.
	var key := CharacterBody2D.new()
	key.name = "SecretKey"
	key.set_script(key_script)
	root.add_child(key)
	var is_carryable := false
	var s: Script = key.get_script()
	while s != null:
		if s.resource_path == carryable_script.resource_path:
			is_carryable = true
			break
		s = s.get_base_script() if s.has_method("get_base_script") else null
	if not is_carryable:
		_fail("KeyItem must extend res://scripts/world/carryable.gd")
	if String(key.get("item_type")) != "key":
		_fail("KeyItem.item_type should be 'key'")
	if bool(key.get("slides_on_kick")):
		_fail("KeyItem must not slide on kick")

	var player := MockPlayer.new() as CharacterBody2D
	player.name = "Player1"
	root.add_child(player)
	if not bool((key as Node).call("pick_up", player, 1)):
		_fail("player should be able to pick up the KeyItem")

	# --- KeyholeExit configuration.
	var keyhole := Area2D.new()
	keyhole.name = "KeyholeExit"
	keyhole.set_script(keyhole_script)
	root.add_child(keyhole)
	if int(keyhole.collision_layer) != 16 or int(keyhole.collision_mask) != (4 | 64):
		_fail("keyhole must be Interactable(16) vs Player|Carryable(4|64)")
	if not bool(keyhole.monitoring):
		_fail("keyhole monitoring should be enabled")

	var signals_fired: Array = []
	keyhole.connect("secret_exit_triggered", func(peer_id: int, sid: String, area: String) -> void:
		signals_fired.append([peer_id, sid, area]))

	# --- Empty-handed player must NOT unlock the secret exit.
	if bool(keyhole.call("try_unlock_by_player", player, ws, stub_net)):
		_fail("empty-handed player must not unlock the secret exit")
	if bool(keyhole.get("is_triggered")):
		_fail("keyhole should still be untriggered")

	# --- Carrying the KeyItem triggers the secret exit.
	player.set("carried_item", key)
	if not bool(keyhole.call("try_unlock_by_player", player, ws, stub_net)):
		_fail("player carrying a key must unlock the secret exit")
	if not bool(keyhole.get("is_triggered")):
		_fail("keyhole.is_triggered should be true after unlocking")
	if not bool(ws.call("is_exit_unlocked", "sunlit_plains", "secret")):
		_fail("WorldState should report the 'secret' exit unlocked")
	if int(ws.get("total_exits_count")) != 1:
		_fail("total_exits_count should be 1, got %d" % int(ws.get("total_exits_count")))
	if signals_fired.size() != 1:
		_fail("secret_exit_triggered should emit exactly once")
	else:
		var ev: Array = signals_fired[0]
		if String(ev[1]) != "sunlit_plains" or String(ev[2]) != "hub_meadow":
			_fail("signal payload mismatch: %s" % str(ev))
	var warps: Array = stub_net.get("warps")
	if warps.size() != 1:
		_fail("stub_net should record exactly one warp request, got %d" % warps.size())

	# --- Key is consumed (hidden, no collision).
	if bool(key.visible):
		_fail("used key must be hidden")

	# --- Duplicate trigger returns false.
	if bool(keyhole.call("try_unlock_by_player", player, ws, stub_net)):
		_fail("second unlock attempt should return false")
	if int(ws.get("total_exits_count")) != 1:
		_fail("duplicate trigger must not add another exit")

	for node in [key, player, keyhole, ws, stub_net]:
		root.remove_child(node)
		node.free()

	print("PASS: M32")
	quit(0)