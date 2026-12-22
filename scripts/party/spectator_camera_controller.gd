extends Node2D

## M83 — Live Friend Spectator Camera.
##
## Lets any player watch a friend playing in another area (or while waiting
## to respawn) without blocking or interfering with either player. Smoothly
## tracks the target peer's position from the shared party roster, cycles
## cleanly through available peers (skipping self and disconnected peers),
## auto-retargets when the watched friend disconnects, and exposes a banner
## string for the spectator HUD.

signal spectator_started(target_peer_id: int, target_area_id: String)
signal spectator_target_changed(target_peer_id: int, target_area_id: String)
signal spectator_stopped()

## The peer id owned by this local client (used to skip self when targeting).
var local_peer_id: int = 1

## True while a friend is being watched.
var is_spectating: bool = false

## Peer id currently being spectated (-1 when not spectating).
var target_peer_id: int = -1

## Area id of the peer currently being spectated ('' when not spectating).
var target_area_id: String = ''

## Optional camera used to render the spectator view (lazily created).
var camera: Camera2D = null

## Exponential smoothing factor applied per second in step_camera().
var follow_smoothing: float = 10.0

## party roster snapshot: peer_id (int) -> { area_id, position, display_name, alive }
var _roster: Dictionary = {}

func _ready() -> void:
	get_camera()

## Returns a Camera2D child node, creating one lazily on first use.
func get_camera() -> Camera2D:
	if camera == null or not is_instance_valid(camera):
		camera = Camera2D.new()
		camera.name = "SpectatorCamera"
		add_child(camera)
	return camera

## Replaces the roster snapshot (peer_id -> info). If we are spectating a
## peer who left the roster, auto-cycles to the next eligible peer or stops
## spectating when none remain.
func update_peer_roster(roster: Dictionary) -> void:
	_roster = roster.duplicate(true)
	if is_spectating and not _roster.has(target_peer_id):
		var eligible: Array[int] = _eligible_peer_ids()
		if eligible.is_empty():
			stop_spectating()
		else:
			_set_target(eligible[0])
			spectator_target_changed.emit(target_peer_id, target_area_id)

## Begin spectating. Uses preferred_peer_id when it is a valid, non-self
## roster entry; otherwise falls back to the first eligible (sorted) peer.
## Returns true when a target was acquired.
func start_spectating(preferred_peer_id: int = -1) -> bool:
	var eligible: Array[int] = _eligible_peer_ids()
	if preferred_peer_id != -1 and eligible.has(preferred_peer_id):
		_set_target(preferred_peer_id)
		is_spectating = true
		spectator_started.emit(target_peer_id, target_area_id)
		return true
	if eligible.is_empty():
		return false
	_set_target(eligible[0])
	is_spectating = true
	spectator_started.emit(target_peer_id, target_area_id)
	return true

## Cycles +direction (default +1) through the sorted eligible peer ids,
## wrapping at both ends. Returns the new target peer id (-1 if none).
func cycle_target(direction: int = 1) -> int:
	if not is_spectating:
		if not start_spectating(-1):
			return -1
	var eligible: Array[int] = _eligible_peer_ids()
	if eligible.is_empty():
		stop_spectating()
		return -1
	var idx: int = eligible.find(target_peer_id)
	if idx == -1:
		idx = 0
	var next_idx: int = (idx + direction) % eligible.size()
	if next_idx < 0:
		next_idx += eligible.size()
	_set_target(eligible[next_idx])
	spectator_target_changed.emit(target_peer_id, target_area_id)
	return target_peer_id

## Stops spectating and resets all spectator state.
func stop_spectating() -> void:
	is_spectating = false
	target_peer_id = -1
	target_area_id = ''
	spectator_stopped.emit()

## Smoothly interpolates the camera toward the target peer's roster
## position and returns the new camera.global_position.
func step_camera(delta: float) -> Vector2:
	var cam := get_camera()
	if is_spectating and _roster.has(target_peer_id):
		var info: Dictionary = _roster[target_peer_id]
		var target_pos: Vector2 = info.get("position", Vector2.ZERO)
		var alpha: float = 1.0 - exp(-follow_smoothing * delta)
		cam.global_position = cam.global_position.lerp(target_pos, clampf(alpha, 0.0, 1.0))
	return cam.global_position

## HUD banner string, e.g. 'SPECTATING: Luigi [w2_1_donut_1]'.
## Returns '' when not spectating.
func get_banner_text() -> String:
	if not is_spectating or not _roster.has(target_peer_id):
		return ""
	var info: Dictionary = _roster[target_peer_id]
	var name_text: String = str(info.get("display_name", "Player"))
	return "SPECTATING: %s [%s]" % [name_text, target_area_id]

## Sorted list of roster peer ids excluding self (disconnected peers are
## simply absent from the roster, so they are skipped automatically).
func _eligible_peer_ids() -> Array[int]:
	var ids: Array[int] = []
	for key in _roster:
		var peer_id := int(key)
		if peer_id != local_peer_id:
			ids.append(peer_id)
	ids.sort()
	return ids

## Applies a new target peer + area from the roster snapshot.
func _set_target(new_peer_id: int) -> void:
	target_peer_id = new_peer_id
	var info: Dictionary = _roster.get(new_peer_id, {})
	target_area_id = str(info.get("area_id", ""))