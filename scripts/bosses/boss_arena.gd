extends Node2D
class_name BossArena

signal fight_started(stage_id: String)
signal late_player_joined(peer_id: int, total_players: int)
signal fight_won(stage_id: String, castle_demolished: bool)

@export var stage_id: String = "castle_1"
@export var arena_bounds: Rect2 = Rect2(0.0, 0.0, 480.0, 320.0)

var state: String = "waiting"
var active_peers: Array[int] = []
var boss_node: Node = null
var _bound_boss: Node = null
var is_castle: bool = true
var castle_demolished: bool = false

func bind_boss(boss: Node) -> void:
	if boss == null or boss == _bound_boss:
		return
	if is_instance_valid(_bound_boss) and _bound_boss.has_signal("boss_defeated") and _bound_boss.is_connected("boss_defeated", _on_boss_defeated):
		_bound_boss.disconnect("boss_defeated", _on_boss_defeated)
	boss_node = boss
	_bound_boss = boss
	if boss_node.has_signal("boss_defeated"):
		boss_node.connect("boss_defeated", _on_boss_defeated)

func player_enter_arena(peer_id: int) -> bool:
	if state == "victory" or peer_id in active_peers:
		return false
	active_peers.append(peer_id)
	if state == "waiting":
		state = "active"
		if boss_node != null:
			boss_node.set("is_active", true)
			if boss_node.has_method("scale_for_players"):
				boss_node.call("scale_for_players", active_peers.size())
		fight_started.emit(stage_id)
	else:
		if boss_node != null and boss_node.has_method("scale_for_players"):
			boss_node.call("scale_for_players", active_peers.size())
		late_player_joined.emit(peer_id, active_peers.size())
	return true

func _on_boss_defeated(_boss_name: String, last_hit_peer_id: int, world_state: Node = null) -> void:
	if state == "victory":
		return
	state = "victory"
	castle_demolished = is_castle
	var ws: Node = world_state if world_state != null else get_node_or_null("/root/WorldState")
	if ws != null and ws.has_method("unlock_exit"):
		ws.call("unlock_exit", stage_id, "normal", last_hit_peer_id)
	fight_won.emit(stage_id, castle_demolished)