extends SceneTree

## M08 headless test: synced interactive world objects.
## Verifies QuestionBlock / BrickBlock / CoinPickup spawning from layout anchors,
## per-peer vs. shared_pickups reward semantics, and brick bump-vs-break behavior.

const TEST_PORT: int = 42438

var _frame_count: int = 0
var _ok: bool = true
var _ran: bool = false

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle one frame before building/verifying.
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
	print("FAIL: M08 — ", message)
	_ok = false

func _run_tests() -> void:
	var area_registry := root.get_node_or_null("AreaRegistry")
	if area_registry == null:
		area_registry = load("res://autoload/area_registry.gd").new()
		area_registry.name = "AreaRegistry"
		root.add_child(area_registry)

	var net := root.get_node_or_null("NetworkManager")
	if net == null:
		net = load("res://autoload/network_manager.gd").new()
		net.name = "NetworkManager"
		root.add_child(net)

	var err: Error = net.host_game("HostPlayer", TEST_PORT, "M08Room", false)
	if err != OK:
		_fail("host_game returned error %d" % err)
		return
	net._register_player_local(2, "P2")  # inject peer 2

	# Load scripts explicitly (don't rely on the global class cache).
	var qb_script: GDScript = load("res://scripts/world/question_block.gd")
	var brick_script: GDScript = load("res://scripts/world/brick_block.gd")
	var coin_script: GDScript = load("res://scripts/world/coin_pickup.gd")

	# Build the hub area and spawn objects from its layout anchors.
	var area: Node2D = (load("res://scripts/world/area_builder.gd") as GDScript).build_area("hub_meadow", area_registry)
	root.add_child(area)

	var blocks: Array = qb_script.spawn_for_area(area)
	var bricks: Array = brick_script.spawn_for_area(area)
	var coins: Array = coin_script.spawn_for_area(area)

	# --- 1) All three object types spawn in hub_meadow ---
	if blocks.size() <= 0:
		_fail("no QuestionBlocks spawned")
	if bricks.size() <= 0:
		_fail("no BrickBlocks spawned")
	if coins.size() <= 0:
		_fail("no CoinPickups spawned")

	var q1 = blocks[0]
	var q2 = blocks[1]
	var coin1 = coins[0]
	var coin2 = coins[1]

	# --- 2) shared_pickups = false: per-peer rewards ---
	net.party_rules["shared_pickups"] = false

	if not q1.hit_from_below(1, net):
		_fail("P1 first hit on QuestionBlock should succeed (per-peer mode)")
	if not q1.hit_from_below(2, net):
		_fail("P2 should also be able to hit the same QuestionBlock (per-peer mode)")
	if q1.hit_from_below(1, net):
		_fail("P1 second hit on same QuestionBlock should return false")
	if int(net.players[1]["coins"]) != 1:
		_fail("P1 should have 1 coin after block hit, got %d" % int(net.players[1]["coins"]))

	if not coin1.collect_by(1, true, net):
		_fail("P1 should collect CoinPickup")
	if not coin1.collect_by(2, true, net):
		_fail("P2 should also collect the same CoinPickup (per-peer mode)")
	if coin1.collect_by(1, true, net):
		_fail("P1 double-collect of same CoinPickup should return false")

	if int(net.players[1]["coins"]) != 2:
		_fail("P1 should have 2 coins total after block+coin, got %d" % int(net.players[1]["coins"]))
	if int(net.players[2]["coins"]) != 2:
		_fail("P2 should have 2 coins total after block+coin, got %d" % int(net.players[2]["coins"]))

	# --- 3) shared_pickups = true: first-collect-wins ---
	net.party_rules["shared_pickups"] = true

	if not q2.hit_from_below(1, net):
		_fail("P1 first hit on shared QuestionBlock should succeed")
	if q2.hit_from_below(2, net):
		_fail("P2 hit on already-spent shared QuestionBlock should return false")

	if not coin2.collect_by(1, true, net):
		_fail("P1 should collect shared CoinPickup first")
	if coin2.collect_by(2, true, net):
		_fail("P2 collecting the same shared CoinPickup should return false")

	if int(net.players[1]["coins"]) != 4:
		_fail("P1 coins wrong after shared round, got %d" % int(net.players[1]["coins"]))
	if int(net.players[2]["coins"]) != 2:
		_fail("P2 coins wrong after shared round, got %d" % int(net.players[2]["coins"]))

	# --- 4) BrickBlock bump vs. break ---
	net.party_rules["shared_pickups"] = false
	var brick = bricks[0]
	if not brick.hit_from_below(1, false):
		_fail("brick bump should return true")
	if bool(brick.is_broken):
		_fail("non-breaking bump should NOT break the brick")
	if not brick.hit_from_below(1, true):
		_fail("breaking hit should return true")
	if not bool(brick.is_broken):
		_fail("brick should be broken after can_break hit")
	if brick.hit_from_below(2, true):
		_fail("hit on an already-broken brick should return false")

	# --- cleanup ---
	net.disconnect_game()
	root.get_node("NetworkManager").free()
	root.get_node("AreaRegistry").free()

	if _ok:
		print("PASS: M08")
	quit(0 if _ok else 1)