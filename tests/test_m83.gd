extends SceneTree

## M83 — Live Friend Spectator Camera. Verifies:
##   - start_spectating() picks a non-self eligible peer and emits spectator_started
##   - step_camera smoothly interpolates toward the target's roster position
##   - get_banner_text() shows the watched friend's display name + area id
##   - cycle_target(±1) wraps cleanly through sorted eligible peers (2 -> 3 -> 4 -> 2, -1 -> 4)
##   - removing the watched peer auto-retargets to another active peer
##   - removing all other peers auto-stops spectating and emits spectator_stopped

const SpectatorCameraControllerScript := preload("res://scripts/party/spectator_camera_controller.gd")

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true
var _started_count: int = 0
var _target_changed_count: int = 0
var _stopped_count: int = 0
var _last_started_peer: int = -1

func _initialize() -> void:
	pass

# Frame-2 runner: let autoloads settle before exercising the controller.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M83")
			quit(0)
		else:
			push_error("M83 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	var controller: Node2D = SpectatorCameraControllerScript.new()
	root.add_child(controller)
	controller.set("local_peer_id", 1)
	controller.spectator_started.connect(_on_spectator_started)
	controller.spectator_target_changed.connect(_on_spectator_target_changed)
	controller.spectator_stopped.connect(_on_spectator_stopped)

	# --- Seed a 4-peer roster (self = peer 1) -------------------------------
	var roster: Dictionary = {
		1: { "area_id": "w1_1", "position": Vector2(0, 0),      "display_name": "Wario", "alive": true },
		2: { "area_id": "w1_1", "position": Vector2(100, 50),   "display_name": "Mario", "alive": true },
		3: { "area_id": "w2_1", "position": Vector2(400, 120),  "display_name": "Luigi", "alive": true },
		4: { "area_id": "w3_1", "position": Vector2(800, 200),  "display_name": "Yoshi", "alive": true },
	}
	controller.call("update_peer_roster", roster)

	# --- Start spectating -> picks peer 2 (never self peer 1) ----------------
	var started: bool = controller.call("start_spectating", -1)
	_check(started, "start_spectating should succeed with eligible peers")
	_check(bool(controller.get("is_spectating")), "should be spectating after start")
	_check(int(controller.get("target_peer_id")) == 2, "default target should be peer 2 (first non-self)")
	_check(str(controller.get("target_area_id")) == "w1_1", "target area should mirror peer 2's area")
	_check(_started_count == 1 and _last_started_peer == 2, "spectator_started must fire exactly once for peer 2")
	_check(controller.get("camera") != null, "controller should own a Camera2D")

	# --- step_camera smoothly tracks the target's position -------------------
	var cam: Camera2D = controller.call("get_camera")
	cam.global_position = Vector2.ZERO
	var pos_a: Vector2 = controller.call("step_camera", 1.0 / 60.0)
	var pos_b: Vector2 = controller.call("step_camera", 1.0 / 60.0)
	_check(pos_a.distance_to(Vector2(100, 50)) < Vector2.ZERO.distance_to(Vector2(100, 50)),
		"camera should move toward (100, 50) on first step")
	_check(pos_b.distance_to(pos_a) > 0.5 and pos_b.distance_to(Vector2(100, 50)) < pos_a.distance_to(Vector2(100, 50)),
		"camera should keep interpolating toward (100, 50)")
	for i in range(60):
		controller.call("step_camera", 1.0 / 60.0)
	_check(controller.call("step_camera", 1.0 / 30.0).distance_to(Vector2(100, 50)) < 1.0,
		"camera should converge on the target position")

	# --- Banner reflects name + area ------------------------------------------
	var banner: String = controller.call("get_banner_text")
	_check(banner.begins_with("SPECTATING:"), "banner must start with 'SPECTATING:'")
	_check(banner.contains("Mario") and banner.contains("[w1_1]"),
		"banner should include the target's name & area, got: %s" % banner)

	# --- Cycling wraps cleanly through sorted eligible peers ------------------
	_check(int(controller.call("cycle_target", 1)) == 3, "cycle +1 from peer 2 -> peer 3")
	_check(int(controller.call("cycle_target", 1)) == 4, "cycle +1 from peer 3 -> peer 4")
	_check(int(controller.call("cycle_target", 1)) == 2, "cycle +1 from peer 4 should wrap -> peer 2")
	_check(int(controller.call("cycle_target", -1)) == 4, "cycle -1 from peer 2 should wrap -> peer 4")
	_check(_target_changed_count >= 4, "each cycle should emit spectator_target_changed")
	var banner_cycled: String = controller.call("get_banner_text")
	_check(banner_cycled.contains("Yoshi") and banner_cycled.contains("[w3_1]"),
		"banner must follow the new target (peer 4), got: %s" % banner_cycled)

	# --- Watched friend disconnects -> auto-retarget ---------------------------
	roster.erase(4)
	controller.call("update_peer_roster", roster)
	var retarget_id: int = int(controller.get("target_peer_id"))
	_check(bool(controller.get("is_spectating")), "should still be spectating after retarget")
	_check(retarget_id == 2 or retarget_id == 3, "should auto-retarget to peer 2 or 3, got %d" % retarget_id)

	# --- Everyone else leaves -> auto-stop -------------------------------------
	roster = { 1: roster[1] }
	controller.call("update_peer_roster", roster)
	_check(not bool(controller.get("is_spectating")), "should stop spectating when no peers remain")
	_check(int(controller.get("target_peer_id")) == -1, "target should reset to -1 after auto-stop")
	_check(_stopped_count == 1, "spectator_stopped must fire exactly once on auto-stop")
	_check(controller.call("get_banner_text") == "", "banner must be empty when not spectating")

	controller.free()
	return false

func _on_spectator_started(target_peer_id: int, _target_area_id: String) -> void:
	_started_count += 1
	_last_started_peer = target_peer_id

func _on_spectator_target_changed(_target_peer_id: int, _target_area_id: String) -> void:
	_target_changed_count += 1

func _on_spectator_stopped() -> void:
	_stopped_count += 1

func _check(condition: bool, message: String) -> void:
	if not condition:
		_ok = false
		push_error("M83 check failed: %s" % message)