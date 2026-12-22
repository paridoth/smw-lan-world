extends SceneTree

## M05 headless test: bidirectional warp portals (pipes & doors).
## Verifies per-area portal spawning, independent per-peer warping via
## NetworkManager, and per-peer cooldown enforcement.

var _frame_count: int = 0
var _ok: bool = true
var _ran: bool = false
var _area_registry: Node = null
var _net: Node = null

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
	print("FAIL: M05 — ", message)
	_ok = false

func _run_tests() -> void:
	_area_registry = root.get_node_or_null("AreaRegistry")
	if _area_registry == null:
		_area_registry = load("res://autoload/area_registry.gd").new()
		_area_registry.name = "AreaRegistry"
		root.add_child(_area_registry)

	_net = root.get_node_or_null("NetworkManager")
	if _net == null:
		_net = load("res://autoload/network_manager.gd").new()
		_net.name = "NetworkManager"
		root.add_child(_net)

	var builder: GDScript = load("res://scripts/world/area_builder.gd")
	var areas: Dictionary = builder.build_all_areas(root, _area_registry)

	var expected_ids: Array[String] = ["hub_meadow", "sunlit_plains", "crystal_cavern", "sky_bridges"]
	if areas.size() != 4:
		_fail("expected 4 area nodes, got %d" % areas.size())

	# Spawn warp portals for every built area.
	for area_id in expected_ids:
		var node: Node2D = areas.get(area_id) as Node2D
		if node == null:
			_fail("missing area node for " + area_id)
			continue
		WarpPortal.spawn_warps_for_area(node)

		# Every area must host >= 2 portals on collision_layer 16.
		var portal_count := 0
		for child in node.get_children():
			var portal := child as WarpPortal
			if portal != null and int(portal.collision_layer) == 16:
				portal_count += 1
		if portal_count < 2:
			_fail(area_id + ": expected >= 2 WarpPortals on layer 16, got " + str(portal_count))

	# --- multiplayer setup: host player 1 + injected peer 2 ---
	var err: Error = _net.host_game("P1", 42437, "WarpTest", false)
	if err != OK:
		_fail("host_game returned error " + str(err))
	if not _net.players.has(1):
		_fail("host did not register local peer 1")
	_net.players[2] = {"name": "P2", "color": Color.BLUE, "area_id": "hub_meadow", "coins": 0, "power_state": "small"}

	if _net.players[1]["area_id"] != "hub_meadow":
		_fail("peer 1 should start in hub_meadow, in " + str(_net.players[1]["area_id"]))
	if _net.players[2]["area_id"] != "hub_meadow":
		_fail("peer 2 setup failed: not in hub_meadow")

	# --- find the hub -> sunlit_plains pipe portal and trigger it for peer 1 ---
	var portal: WarpPortal = null
	var hub_node: Node2D = areas.get("hub_meadow") as Node2D
	if hub_node != null:
		for child in hub_node.get_children():
			var candidate := child as WarpPortal
			if candidate != null and candidate.target_area == "sunlit_plains":
				portal = candidate
				break
	if portal == null:
		_fail("hub_meadow has no portal targeting sunlit_plains")
	else:
		var player := Node2D.new()
		player.name = "TestPlayer"
		root.add_child(player)
		player.set_meta("peer_id", 1)

		if not portal.try_activate_for_player(player, true, false):
			_fail("try_activate_for_player returned false on first call (pipe_down + Down input)")
		else:
			var warped_area := str(_net.players[1]["area_id"])
			if warped_area != "sunlit_plains":
				_fail("peer 1 should be in sunlit_plains after warp, in " + warped_area)
			# Peer 2 must remain untouched — independent per-player warping.
			var p2_area := str(_net.players[2]["area_id"])
			if p2_area != "hub_meadow":
				_fail("peer 2 should remain in hub_meadow, in " + p2_area)

		# Immediate second activation must be rejected by the cooldown.
		if portal.try_activate_for_player(player, true, false):
			_fail("second immediate try_activate_for_player should fail due to cooldown")

		player.queue_free()

	# --- cleanup ---
	for area_id in areas:
		var node: Node2D = areas[area_id]
		root.remove_child(node)
		node.free()
	if is_instance_valid(_net):
		_net.disconnect_game()
		root.remove_child(_net)
		_net.free()
	if is_instance_valid(_area_registry):
		root.remove_child(_area_registry)
		_area_registry.free()

	if _ok:
		print("PASS: M05")
	else:
		print("FAIL: M05 assertions failed")
	quit(0 if _ok else 1)