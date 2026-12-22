extends Area2D
class_name CameraZone

## M57 — Camera Zones, Auto-Scroll & Bonus Sub-Areas.
## Locked camera rooms (boss arenas, bonus sub-areas) clamp each player's
## Camera2D to a fixed rect, while optional auto-scroll sections drive a
## moving scroll window that is LAN-safe: it starts when the FIRST player
## enters the zone, and trailing/latecomer players are smoothly clamped
## inside the active scroll window so nobody gets stranded off-screen.

signal zone_entered_by_player(peer_id: int, zone_bounds: Rect2)
signal autoscroll_started()
signal autoscroll_finished()

@export var zone_id: String = "zone_0"
@export var zone_bounds: Rect2 = Rect2(0, 0, 640, 360)  # world-space camera limit rect
@export var is_autoscroll: bool = false
@export var autoscroll_speed: Vector2 = Vector2(52.0, 0.0)
@export var autoscroll_end_x: float = 1280.0
@export var is_bonus_room: bool = false
@export var bonus_return_area: String = ""
@export var bonus_return_spawn: String = "default"

# --- Auto-scroll runtime state (host-authoritative in multiplayer) ---
var autoscroll_active: bool = false
var autoscroll_done: bool = false
var scroll_window_x: float = 0.0
var viewport_width: float = 640.0

func _ready() -> void:
	collision_layer = 16  # Layer 5: Interactable
	collision_mask = 4    # Layer 3: Player
	monitoring = true
	var shape := RectangleShape2D.new()
	shape.size = zone_bounds.size
	var collider := CollisionShape2D.new()
	collider.shape = shape
	add_child(collider)
	body_entered.connect(_on_body_entered)

# ------------------------------------------------------------------ public API

## Effective camera limit rect for the current scroll position.
func get_effective_camera_limits() -> Rect2:
	if not is_autoscroll:
		return zone_bounds
	return Rect2(scroll_window_x, zone_bounds.position.y, viewport_width, zone_bounds.size.y)

## Called when a player enters this zone. Starts the auto-scroll on first
## entry (latecomers snap inside the active window), pushes the effective
## limits onto the player, and emits zone_entered_by_player. Returns limits.
func trigger_enter(player: Node) -> Rect2:
	if is_autoscroll and not autoscroll_active and not autoscroll_done:
		autoscroll_active = true
		scroll_window_x = zone_bounds.position.x
		autoscroll_started.emit()
	var limits: Rect2 = get_effective_camera_limits()
	if player != null and player.has_method("apply_area_camera_limits"):
		player.apply_area_camera_limits(limits)
	var peer_id: int = 1
	if player != null and "peer_id" in player:
		peer_id = int(player.get("peer_id"))
	zone_entered_by_player.emit(peer_id, limits)
	return limits

## Advances an active auto-scroll section by delta seconds and keeps every
## listed player inside the moving scroll window (LAN-safe drag along).
func step_autoscroll(delta: float, players: Array = []) -> void:
	if not is_autoscroll or not autoscroll_active or autoscroll_done:
		return
	scroll_window_x = minf(autoscroll_end_x - viewport_width, \
			scroll_window_x + autoscroll_speed.x * delta)
	var limits: Rect2 = get_effective_camera_limits()
	for p in players:
		if p == null:
			continue
		if p.has_method("apply_area_camera_limits"):
			p.apply_area_camera_limits(limits)
		if p is Node2D:
			# Smoothly clamp trailing/latecomer players inside the window so
			# nobody gets stranded off-screen or left behind at the edge.
			var node := p as Node2D
			node.global_position.x = clampf(node.global_position.x, \
					limits.position.x + 16.0, limits.end.x - 16.0)
	if scroll_window_x >= autoscroll_end_x - viewport_width:
		autoscroll_active = false
		autoscroll_done = true
		autoscroll_finished.emit()

# ------------------------------------------------------------------ internals

func _on_body_entered(body: Node2D) -> void:
	trigger_enter(body)