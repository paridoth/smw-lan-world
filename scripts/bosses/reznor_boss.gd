extends "res://scripts/bosses/boss_base.gd"
class_name ReznorBoss

const WHEEL_RADIUS: float = 84.0
const WHEEL_ANGULAR_SPEED: float = 1.15
const FIRE_INTERVAL: float = 2.2
const CRUMBLE_TRIGGER_DEFEATED: int = 2

signal rhino_defeated(slot_index: int, remaining_rhinos: int, by_peer_id: int)
signal floor_crumble_started()
signal fireball_breathed(slot_index: int, origin: Vector2)

var wheel_angle: float = 0.0
var rhino_alive: Array[bool] = [true, true, true, true]
var floor_crumbling: bool = false
var _fire_timer: float = FIRE_INTERVAL

var _slot_markers: Array[ColorRect] = []

func _ready() -> void:
	boss_name = "Reznor"
	base_hp = 4
	hp_per_extra_player = 0
	super()
	_build_wheel_visuals()

func _build_wheel_visuals() -> void:
	var wheel_visual := Node2D.new()
	wheel_visual.name = "WheelVisuals"
	add_child(wheel_visual)
	_slot_markers.clear()
	for i in range(4):
		var marker := ColorRect.new()
		marker.name = "SlotMarker%d" % i
		marker.color = Color(0.85, 0.35, 0.2) if rhino_alive[i] else Color(0.4, 0.4, 0.4)
		marker.size = Vector2(16.0, 8.0)
		marker.position = -marker.size * 0.5
		wheel_visual.add_child(marker)
		_slot_markers.append(marker)
	_update_wheel_visuals()

func _update_wheel_visuals() -> void:
	for i in range(_slot_markers.size()):
		var slot_pos: Vector2 = get_slot_world_pos(i) - global_position
		_slot_markers[i].position = slot_pos - _slot_markers[i].size * 0.5
		if rhino_alive[i]:
			_slot_markers[i].color = Color(0.85, 0.35, 0.2)
		else:
			_slot_markers[i].color = Color(0.4, 0.4, 0.4)

func _process(_delta: float) -> void:
	if not is_defeated:
		_update_wheel_visuals()

func get_slot_world_pos(slot_index: int) -> Vector2:
	var ang: float = wheel_angle + float(slot_index) * (TAU / 4.0)
	return global_position + Vector2(cos(ang), sin(ang)) * WHEEL_RADIUS

func get_alive_count() -> int:
	var count: int = 0
	for alive in rhino_alive:
		if alive:
			count += 1
	return count

func bump_platform_from_below(slot_index: int, by_peer_id: int = 1) -> bool:
	if is_defeated or slot_index < 0 or slot_index >= rhino_alive.size():
		return false
	if not rhino_alive[slot_index]:
		return false
	rhino_alive[slot_index] = false
	var remaining: int = get_alive_count()
	hp = remaining
	rhino_defeated.emit(slot_index, remaining, by_peer_id)
	if not floor_crumbling and (rhino_alive.size() - remaining) >= CRUMBLE_TRIGGER_DEFEATED:
		floor_crumbling = true
		floor_crumble_started.emit()
	if remaining == 0:
		is_defeated = true
		visible = false
		set_deferred("collision_layer", 0)
		boss_defeated.emit(boss_name, by_peer_id)
	return true

func step_reznor(delta: float) -> void:
	if is_defeated or not is_active:
		return
	wheel_angle += WHEEL_ANGULAR_SPEED * delta
	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire_timer = FIRE_INTERVAL
		for slot in range(rhino_alive.size()):
			if rhino_alive[slot]:
				fireball_breathed.emit(slot, get_slot_world_pos(slot))
				break