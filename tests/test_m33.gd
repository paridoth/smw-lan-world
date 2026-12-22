extends SceneTree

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

func _run_tests() -> void:
	var ws := root.get_node_or_null("WorldState")
	if ws == null:
		ws = load("res://autoload/world_state.gd").new()
		ws.name = "WorldState"
		root.add_child(ws)
	ws.reset_state()

	var ok: bool = true
	var stage := "sunlit_plains"

	# --- collecting coins 0..3 leaves the stage incomplete ---
	for i in range(4):
		if not bool(ws.collect_dragon_coin(stage, i)):
			print("FAIL: collect_dragon_coin(", i, ") returned false")
			ok = false
	if int(ws.get_stage_dragon_coin_count(stage)) != 4:
		print("FAIL: expected 4 coins collected, got ", ws.get_stage_dragon_coin_count(stage))
		ok = false
	if bool(ws.is_stage_dragon_coins_complete(stage)):
		print("FAIL: stage reported complete with only 4 coins")
		ok = false

	# --- duplicate coin_index is rejected ---
	var hits: Array = []
	ws.dragon_coin_collected.connect(_on_coin.bind(hits))
	if bool(ws.collect_dragon_coin(stage, 2)):
		print("FAIL: duplicate coin_index 2 returned true")
		ok = false
	if hits.size() != 0:
		print("FAIL: duplicate emit leaked dragon_coin_collected")
		ok = false

	# --- collecting the final coin completes the stage & emits signal ---
	var completion_hits: Array = []
	ws.stage_all_dragon_coins_collected.connect(_on_stage_complete.bind(completion_hits))
	if not bool(ws.collect_dragon_coin(stage, 4)):
		print("FAIL: collect_dragon_coin(4) returned false")
		ok = false
	if not bool(ws.is_stage_dragon_coins_complete(stage)):
		print("FAIL: stage not complete after 5th coin")
		ok = false
	if completion_hits.size() != 1 or str(completion_hits[0]) != stage:
		print("FAIL: stage_all_dragon_coins_collected not emitted correctly: ", completion_hits)
		ok = false

	# --- exit / switch palace unlocks feed the progress summary ---
	if not bool(ws.unlock_exit("sunlit_plains", "normal")):
		print("FAIL: unlock_exit(normal) returned false")
		ok = false
	if not bool(ws.unlock_exit("crystal_cavern", "secret")):
		print("FAIL: unlock_exit(secret) returned false")
		ok = false
	if not bool(ws.unlock_switch_palace("yellow")):
		print("FAIL: unlock_switch_palace(yellow) returned false")
		ok = false

	var summary: Dictionary = ws.get_progress_summary()
	if int(summary.get("exits", -1)) != 2:
		print("FAIL: summary exits != 2, got ", summary.get("exits"))
		ok = false
	if int(summary.get("target_exits", -1)) != 96:
		print("FAIL: summary target_exits != 96, got ", summary.get("target_exits"))
		ok = false
	if int(summary.get("switches_unlocked", -1)) != 1:
		print("FAIL: summary switches_unlocked != 1, got ", summary.get("switches_unlocked"))
		ok = false
	if int(summary.get("dragon_coins", -1)) != 5:
		print("FAIL: summary dragon_coins != 5, got ", summary.get("dragon_coins"))
		ok = false
	if int(summary.get("perfect_stages", -1)) != 1:
		print("FAIL: summary perfect_stages != 1, got ", summary.get("perfect_stages"))
		ok = false

	ws.free()

	if ok:
		print("PASS: M33")
	else:
		print("FAIL: M33 assertions failed")
	quit(0 if ok else 1)

func _on_coin(_stage_id: String, _coin_index: int, hits: Array) -> void:
	hits.append(_coin_index)

func _on_stage_complete(stage_id: String, hits: Array) -> void:
	hits.append(stage_id)