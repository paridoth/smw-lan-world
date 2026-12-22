extends SceneTree

## M68 — Campaign audit test: CampaignAuditor.run_full_audit() must report a
## healthy campaign — all stage JSONs validate + instantiate, the overworld
## graph is 100% reachable from ow_w1_1 with no dangling edges, and the
## front/back/special door contracts hold.

const AUDITOR_PATH := "res://scripts/campaign/campaign_auditor.gd"

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle before auditing.
func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	_frames += 1
	if _frames < 2:
		return false
	_ran = true
	_run_test()
	return true

# ------------------------------------------------------------------ helpers

func _fail(message: String) -> void:
	print("FAIL: M68 — ", message)
	_ok = false

# ------------------------------------------------------------------ test body

func _run_test() -> void:
	var auditor_script: GDScript = load(AUDITOR_PATH) as GDScript
	if auditor_script == null:
		_fail("could not load campaign_auditor.gd")
		_finish()
		return

	var result: Dictionary = auditor_script.run_full_audit()
	var stage_audit: Dictionary = result.get("stage_audit", {})
	var graph_audit: Dictionary = result.get("graph_audit", {})

	if not bool(result.get("ok", false)):
		for err in result.get("errors", []):
				print("  audit error: ", str(err))
	if not bool(result.get("ok", false)):
		_fail("run_full_audit() did not return ok")

	var errors: Array = result.get("errors", [])
	if not errors.is_empty():
		_fail("expected empty errors array, got %d entries" % errors.size())

	var stage_count := int(stage_audit.get("stage_count", 0))
	if stage_count < 65:
		_fail("stage_count should be >= 65, got %d" % stage_count)
	var worlds_covered := int(stage_audit.get("worlds_covered", 0))
	if worlds_covered != 9:
		_fail("worlds_covered should be 9, got %d" % worlds_covered)

	var node_count := int(graph_audit.get("node_count", -1))
	var reachable_count := int(graph_audit.get("reachable_count", -1))
	if node_count != reachable_count:
		_fail("graph not fully reachable: %d/%d nodes" % [reachable_count, node_count])
	if bool(graph_audit.get("front_door_reachable", false)) != true:
		_fail("front door broken (ow_w7_final_castle unreachable)")
	if bool(graph_audit.get("back_door_connected", false)) != true:
		_fail("back door broken (ow_star_5 links)")
	if bool(graph_audit.get("special_loop_connected", false)) != true:
		_fail("special loop broken (ow_special_8 -> ow_w1_1)")

	print("M68 audit: stages=%d worlds=%d dragon_coins=%d exits=%d/%d(nodes/secret) graph=%d nodes, %d reachable, front/back/special doors OK" % [
		stage_count,
		worlds_covered,
		int(stage_audit.get("total_dragon_coins", 0)),
		reachable_count,
		int(stage_audit.get("total_secret_exits", 0)),
		node_count,
		reachable_count,
	])

	_finish()

func _finish() -> void:
	if _ok:
		print("PASS: M68")
	quit(0 if _ok else 1)