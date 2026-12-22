extends SceneTree

var _frames: int = 0

func _initialize() -> void:
	pass

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	_run_tests()
	return true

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

	var ok: bool = true

	# --- host_game registers host peer 1 in STARTING_AREA ---
	var err: Error = net.host_game("HostPlayer", 42430, "TestRoom", false)
	if err != OK:
		print("FAIL: host_game returned error ", err)
		ok = false
	if not net.players.has(1):
		print("FAIL: players missing peer 1 after host_game")
		ok = false
	elif str(net.players[1]["area_id"]) != "hub_meadow":
		print("FAIL: peer 1 not in hub_meadow")
		ok = false

	# --- party rule toggle updates rules and emits signal ---
	var rules_hits: Array = []
	net.party_rules_changed.connect(_on_rules_changed.bind(rules_hits))
	net.set_party_rule("player_solid_collision", true)
	if bool(net.party_rules["player_solid_collision"]) != true:
		print("FAIL: player_solid_collision not updated")
		ok = false
	if rules_hits.is_empty():
		print("FAIL: party_rules_changed not emitted")
		ok = false

	# --- warp moves peer 1 to crystal_cavern with exact spawn position ---
	var warp_hits: Array = []
	net.player_area_changed.connect(_on_area_changed.bind(warp_hits))
	net.request_area_warp("crystal_cavern", "from_hub")
	var expected_spawn: Vector2 = area_registry.get_world_spawn("crystal_cavern", "from_hub")
	if warp_hits.is_empty():
		print("FAIL: player_area_changed not emitted for warp")
		ok = false
	else:
		var hit: Array = warp_hits[0]
		if int(hit[0]) != 1 or str(hit[1]) != "crystal_cavern" or hit[2] != expected_spawn:
			print("FAIL: warp payload mismatch (", hit, ")")
			ok = false

	# --- area membership queries ---
	var in_cavern: Array[int] = net.get_players_in_area("crystal_cavern")
	if in_cavern != [1]:
		print("FAIL: get_players_in_area('crystal_cavern') != [1], got ", in_cavern)
		ok = false
	if not net.get_players_in_area("hub_meadow").is_empty():
		print("FAIL: get_players_in_area('hub_meadow') not empty")
		ok = false

	# --- coins are server-authoritative and synced ---
	net.add_coin_for_player(1, 5)
	if int(net.players[1]["coins"]) != 5:
		print("FAIL: add_coin_for_player did not set coins to 5")
		ok = false

	# --- disconnect clears state cleanly ---
	net.disconnect_game()
	if not net.players.is_empty():
		print("FAIL: players not cleared after disconnect_game")
		ok = false
	if net.multiplayer.multiplayer_peer != null:
		print("FAIL: multiplayer_peer not reset to null")
		ok = false

	root.get_node("NetworkManager").free()
	root.get_node("AreaRegistry").free()

	if ok:
		print("PASS: M02")
	else:
		print("FAIL: M02 assertions failed")
	quit(0 if ok else 1)

func _on_rules_changed(_rules: Dictionary, hits: Array) -> void:
	hits.append(1)

func _on_area_changed(peer_id: int, area_id: String, spawn_pos: Vector2, hits: Array) -> void:
	hits.append([peer_id, area_id, spawn_pos])