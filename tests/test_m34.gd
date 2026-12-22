extends SceneTree

var _ran: bool = false
var _frames: int = 0

const TEST_PATH: String = "user://saves/test_m34_world.json"
const TEST_BAK: String = "user://saves/test_m34_world.json.bak"

func _initialize() -> void:
	pass

func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2 or _ran:
		return false
	_ran = true
	_run_tests()
	return true

func _run_tests() -> void:
	var ws := root.get_node_or_null("WorldState")
	if ws == null:
		ws = load("res://autoload/world_state.gd").new()
		ws.name = "WorldState"
		root.add_child(ws)
	ws.reset_state()

	var ok: bool = true
	var party_rules := {"shared_pickups": true}

	# --- populate progress and save ---
	if not bool(ws.unlock_switch_palace("yellow")):
		print("FAIL: unlock yellow failed")
		ok = false
	if not bool(ws.unlock_switch_palace("blue")):
		print("FAIL: unlock blue failed")
		ok = false
	if not bool(ws.unlock_exit("s1", "normal")):
		print("FAIL: unlock s1 normal failed")
		ok = false
	if not bool(ws.unlock_exit("s2", "secret")):
		print("FAIL: unlock s2 secret failed")
		ok = false
	for i in range(3):
		ws.collect_dragon_coin("sunlit_plains", i)

	var err: Error = ws.save_to_file(TEST_PATH, party_rules)
	if err != OK:
		print("FAIL: save_to_file returned ", err)
		ok = false
	if not FileAccess.file_exists(TEST_PATH):
		print("FAIL: save file missing at ", TEST_PATH)
		ok = false

	# --- second save creates .bak backup of the first version ---
	err = ws.save_to_file(TEST_PATH, party_rules)
	if err != OK:
		print("FAIL: second save_to_file returned ", err)
		ok = false
	if not FileAccess.file_exists(TEST_BAK):
		print("FAIL: no .bak backup after second save")
		ok = false

	# --- reset then load restores exact progress ---
	ws.reset_state()
	if int(ws.get_total_dragon_coins()) != 0 or ws.total_exits_count != 0:
		print("FAIL: reset_state did not clear progress")
		ok = false
	var loaded: Dictionary = ws.load_from_file(TEST_PATH)
	if loaded.is_empty():
		print("FAIL: load_from_file returned empty dict")
		quit(1)
		return
	if not bool(loaded["switch_palaces"]["yellow"]):
		print("FAIL: yellow switch not restored")
		ok = false
	if not bool(loaded["switch_palaces"]["blue"]):
		print("FAIL: blue switch not restored")
		ok = false
	if not bool(loaded["party_rules"]["shared_pickups"]):
		print("FAIL: party_rules not restored (shared_pickups != true)")
		ok = false

	var switches: Dictionary = ws.switch_palaces
	if not bool(switches["yellow"]) or not bool(switches["blue"]):
		print("FAIL: WorldState switches not restored")
		ok = false
	if ws.total_exits_count != 2:
		print("FAIL: expected total_exits_count == 2, got ", ws.total_exits_count)
		ok = false
	if int(ws.get_total_dragon_coins()) != 3:
		print("FAIL: expected 3 dragon coins, got ", ws.get_total_dragon_coins())
		ok = false

	# --- corrupt the primary file; load should recover from .bak ---
	var f := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string("{bad json")
		f.close()
	else:
		print("FAIL: could not corrupt primary save file")
		ok = false
	if ok:
		ws.reset_state()
		var recovered: Dictionary = ws.load_from_file(TEST_PATH)
		if recovered.is_empty():
			print("FAIL: .bak recovery returned empty dict")
			ok = false
		elif not bool(recovered.get("party_rules", {}).get("shared_pickups", false)):
			print("FAIL: .bak recovery lost party_rules")
			ok = false
		elif int(ws.total_exits_count) != 2 or int(ws.get_total_dragon_coins()) != 3:
			print("FAIL: .bak recovery state mismatch (exits=", ws.total_exits_count, ")")
			ok = false

	# --- cleanup ---
	var dir := DirAccess.open("user://saves")
	if dir != null:
		dir.remove("test_m34_world.json")
		dir.remove("test_m34_world.json.bak")

	if ok:
		print("PASS: M34")
		quit(0)
	else:
		print("FAIL: M34")
		quit(1)