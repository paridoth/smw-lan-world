extends SceneTree

## M90 — Collaborative LAN Level Editor, custom pack browser & user://mods loader test.

const EDITOR_SCRIPT := "res://scripts/editor/coop_level_editor.gd"
const LOADER_SCRIPT := "res://scripts/editor/mod_pack_loader.gd"
const PACK_DIR := "user://test_m90_mods/pack_alpha"
const STAGE_PATH := "user://test_m90_mods/pack_alpha/custom_1.json"

var _ran: bool = false
var _frames: int = 0


func _initialize() -> void:
	pass


func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2 or _ran:
		return false
	_ran = true
	_run_tests()
	return true


# ------------------------------------------------------------------ test body

func _run_tests() -> void:
	var ok := true
	var EditorScript: Script = load(EDITOR_SCRIPT)
	var LoaderScript: Script = load(LOADER_SCRIPT)
	if EditorScript == null or LoaderScript == null:
		print("FAIL: could not load editor/mod loader scripts")
		_finish(false)
		return

	# --- two peers collaborate on one stage ---
	var host: Node = EditorScript.new()
	host.call("new_stage", "custom_1", "Coop Custom Stage")
	var peer2: Node = EditorScript.new()
	peer2.call("new_stage", "custom_1", "Coop Custom Stage")

	# Peer 1 (id 1) lays terrain + progression markers; ops replicate to peer2.
	var p1_ops := [
		["add_solid", {"x": 0, "y": 14, "w": 60, "h": 2}],
		["add_solid", {"x": 20, "y": 11, "w": 6, "h": 2}],
		["set_midpoint", {"x": 30, "y": 10}],
		["set_goal", {"x": 55, "y": 10}],
	]
	for op_def in p1_ops:
		var result: Dictionary = host.call("apply_op", 1, op_def[0], op_def[1])
		if not bool(result["ok"]):
			print("FAIL: host op ", op_def[0], " rejected")
			ok = false
			continue
		var replicated: Dictionary = result["op"]
		peer2.call("apply_op", int(replicated["peer_id"]), str(replicated["op_type"]), replicated["payload"])

	# Peer 2 (id 2) decorates with coins/blocks/enemies; ops replicate back.
	var p2_ops := [
		["add_coin", {"x": 10, "y": 12}],
		["add_coin", {"x": 22, "y": 9}],
		["add_dragon_coin", {"x": 24, "y": 9}],
		["add_block", {"type": "question", "x": 12, "y": 10}],
		["add_enemy", {"type": "galoomba", "x": 40, "y": 13}],
	]
	for op_def in p2_ops:
		var result: Dictionary = peer2.call("apply_op", 2, op_def[0], op_def[1])
		if not bool(result["ok"]):
			print("FAIL: peer2 op ", op_def[0], " rejected")
			ok = false
			continue
		var replicated: Dictionary = result["op"]
		host.call("apply_op", int(replicated["peer_id"]), str(replicated["op_type"]), replicated["payload"])

	# --- deterministic convergence: identical stage_data on both peers ---
	if host.get("stage_data") != peer2.get("stage_data"):
		print("FAIL: peer stage_data diverged after op replication")
		ok = false

	# --- undo/redo per peer ---
	var enemies_before: int = (peer2.call("get", "stage_data") as Dictionary)["enemies"].size()
	if enemies_before != 1:
		print("FAIL: expected 1 enemy before undo, got ", enemies_before)
		ok = false
	if not bool(peer2.call("undo")):
		print("FAIL: undo() returned false with non-empty stack")
		ok = false
	elif (peer2.call("get", "stage_data") as Dictionary)["enemies"].size() != 0:
		print("FAIL: undo() did not remove the last enemy op")
		ok = false
	if not bool(peer2.call("redo")):
		print("FAIL: redo() returned false")
		ok = false
	elif (peer2.call("get", "stage_data") as Dictionary)["enemies"].size() != 1:
		print("FAIL: redo() did not restore the enemy op")
		ok = false

	# --- instant validation of the collaborative stage ---
	var validation: Dictionary = host.call("validate_current_stage")
	if not bool(validation["ok"]):
		print("FAIL: collaborative stage failed validation: ", validation.get("errors"))
		ok = false

	# --- playtest export into a custom pack directory ---
	DirAccess.make_dir_recursive_absolute(PACK_DIR)
	if not bool(host.call("export_to_json", STAGE_PATH)):
		print("FAIL: export_to_json failed")
		ok = false

	# --- mod pack browser discovers the exported stage ---
	var stages: Array = LoaderScript.call("discover_custom_stages", "user://test_m90_mods")
	if stages.size() != 1:
		print("FAIL: expected 1 valid custom stage, found ", stages.size())
		ok = false
	else:
		var entry: Dictionary = stages[0]
		if str(entry.get("pack_name", "")) != "pack_alpha" or str(entry.get("id", "")) != "custom_1":
			print("FAIL: discovered stage metadata mismatch: ", entry)
			ok = false

	# --- instantiate the discovered custom stage as a playable node ---
	var stage_node: Node2D = LoaderScript.call("load_custom_stage_node", STAGE_PATH)
	if stage_node == null:
		print("FAIL: load_custom_stage_node returned null")
		ok = false
	else:
		root.add_child(stage_node)
		if str((stage_node.get_meta("stage_data", {}) as Dictionary).get("id", "")) != "custom_1":
			print("FAIL: instantiated node missing stage_data meta")
			ok = false
		stage_node.queue_free()

	host.free()
	peer2.free()

	# --- clean up the temp mod directory ---
	_remove_tree("user://test_m90_mods")
	var user_dir := DirAccess.open("user://")
	if user_dir != null:
		user_dir.remove("test_m90_mods")

	_finish(ok)


func _remove_tree(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		_remove_tree(path.path_join(sub))
		d.change_dir(sub)
		d.remove(".")
		d.change_dir("..")


func _finish(passed: bool) -> void:
	if passed:
		print("PASS: M90")
	else:
		print("FAILURES in M90 test run")
	quit(0 if passed else 1)