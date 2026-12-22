extends SceneTree
## M89 — Live AI Frontier: Endless Star Road streaming generated areas. Verifies:
##   - Host generates frontier stages 0/1/2 with cached repeat -> identical checksum
##   - pack_stage_for_lan(1) -> client_receive_stage_packet() ok, identical checksum
##   - Client instantiate_frontier_stage(1) returns a valid Node2D that frees cleanly
##   - Tampered (corrupted-checksum) packet is REJECTED
##   - mark_frontier_cleared(0, 1) unlocks frontier index 1 + emits signal

const ManagerScript := preload("res://scripts/gen/ai_frontier_manager.gd")

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true
var _cleared_signals: Array[Dictionary] = []


func _initialize() -> void:
	pass


func _check(cond: bool, label: String) -> void:
	if not cond:
		_ok = false
		push_error("M89 check failed: " + label)


# Frame-2 runner so autoloads settle before exercising the frontier managers.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M89")
			quit(0)
		else:
			push_error("M89 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	# --- Host & client managers ---
	var host_mgr: Node = ManagerScript.new()
	root.add_child(host_mgr)
	host_mgr.world_seed = 2026
	var client_mgr: Node = ManagerScript.new()
	root.add_child(client_mgr)

	host_mgr.frontier_stage_cleared.connect(
		func(fi: int, _sid: String, peer_id: int) -> void:
			_cleared_signals.append({ "index": fi, "peer": peer_id }))

	# --- Host generates frontier stages 0, 1, 2; caching on repeat of index 0 ---
	for i in 3:
		var rec: Dictionary = host_mgr.host_get_or_generate_stage(i)
		_check(not (rec["stage_data"] as Dictionary).is_empty(), "stage %d generated" % i)
		_check(String((rec["stage_data"] as Dictionary).get("id", "")) == "frontier_%d" % i,
			"stage %d id" % i)
	var rec0: Dictionary = host_mgr.host_get_or_generate_stage(0)
	var rec0_again: Dictionary = host_mgr.host_get_or_generate_stage(0)
	_check(String(rec0["checksum"]) == String(rec0_again["checksum"]), "cached repeat identical checksum")

	# --- Host packs stage 1; client receives & verifies ---
	var packet: Dictionary = host_mgr.pack_stage_for_lan(1)
	_check(String(packet["checksum"]) == String(host_mgr.stage_cache[1]["checksum"]), "packet checksum matches cache")
	var result: Dictionary = client_mgr.client_receive_stage_packet(packet)
	_check(result["ok"] as bool, "client accepts valid packet: %s" % String(result.get("error", "")))
	_check(String((result["stage_data"] as Dictionary).get("id", "")) == "frontier_1", "client stage_data id")

	# --- Client instantiates the identical area & frees cleanly ---
	var node: Node2D = client_mgr.instantiate_frontier_stage(1)
	_check(node != null and node is Node2D, "client instantiate returns Node2D")
	if node != null:
		node.free()
		_check(not is_instance_valid(node), "node invalid after free")

	# --- Tampered packet REJECTED ---
	var bad_packet: Dictionary = packet.duplicate(true)
	bad_packet["checksum"] = String(packet["checksum"]) + "deadbeef"
	var rejected: Dictionary = client_mgr.client_receive_stage_packet(bad_packet)
	_check(not (rejected["ok"] as bool), "tampered packet rejected")

	# --- Clearing frontier 0 unlocks index 1 + emits signal ---
	var unlocked: int = host_mgr.mark_frontier_cleared(0, 1)
	_check(unlocked == 1, "mark_frontier_cleared unlocks next frontier")
	_check(_cleared_signals.size() == 1 and int(_cleared_signals[0]["index"]) == 0
		and int(_cleared_signals[0]["peer"]) == 1, "frontier_stage_cleared emitted")
	_check(bool((host_mgr.stage_cache[0] as Dictionary).get("cleared", false)), "stage marked cleared")

	host_mgr.queue_free()
	client_mgr.queue_free()
	return false