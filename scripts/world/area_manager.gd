extends Node
class_name AreaManager

# M51 — On-Demand AreaManager & Chunk Streaming + Interest Filtering.
# A 64+ stage world only keeps OCCUPIED areas loaded in memory:
# - Server mode: every area occupied by any player stays loaded; newly empty
#   areas get a grace-period countdown before they unload (so players warping
#   back don't pay a load hitch).
# - Client mode: ONLY the local player's current area is kept loaded — the
#   client never renders anyone else's chunks.

signal area_loaded(area_id: String, area_node: Node2D)
signal area_unloaded(area_id: String)

const DEFAULT_UNLOAD_GRACE_SEC: float = 30.0

var is_server_mode: bool = true          # true = keep all occupied areas loaded; false (client) = keep ONLY local_area_id loaded!
var unload_grace_sec: float = DEFAULT_UNLOAD_GRACE_SEC
var loaded_areas: Dictionary = {}        # area_id -> Node2D
var _empty_timers: Dictionary = {}       # area_id -> float (countdown while 0 players occupy it)
var _world_root: Node = null
var _area_registry: Node = null
var _area_builder_script: GDScript = null


func setup(world_root: Node, area_registry: Node, server_mode: bool = true) -> void:
	_world_root = world_root
	_area_registry = area_registry
	is_server_mode = server_mode
	if _area_builder_script == null:
		_area_builder_script = load("res://scripts/world/area_builder.gd")


func ensure_area_loaded(area_id: String) -> Node2D:
	if loaded_areas.has(area_id):
		_empty_timers.erase(area_id)
		return loaded_areas[area_id]

	var node: Node2D = _build_area(area_id)
	node.name = "Area_" + area_id
	_world_root.add_child(node)
	loaded_areas[area_id] = node
	area_loaded.emit(area_id, node)
	return node


func unload_area(area_id: String) -> bool:
	if not loaded_areas.has(area_id):
		return false
	var node: Node2D = loaded_areas[area_id]
	loaded_areas.erase(area_id)
	_empty_timers.erase(area_id)
	if is_instance_valid(node):
		node.queue_free()
	area_unloaded.emit(area_id)
	return true


func sync_for_players(players_dict: Dictionary, local_peer_id: int = 1) -> void:
	var needed_ids: Dictionary = {} # area_id -> true (deduped set of required areas)

	if is_server_mode:
		for player in players_dict.values():
			var pdata: Dictionary = player
			if pdata.has("area_id"):
				needed_ids[str(pdata["area_id"])] = true
	else:
		if players_dict.has(local_peer_id):
			var local_data: Dictionary = players_dict[local_peer_id]
			if local_data.has("area_id"):
				needed_ids[str(local_data["area_id"])] = true

	for area_id in needed_ids:
		ensure_area_loaded(String(area_id))

	for area_id in loaded_areas.keys():
		if needed_ids.has(area_id):
			continue
		if not is_server_mode:
			# Client only renders its own area — unload strangers immediately.
			unload_area(String(area_id))
		elif not _empty_timers.has(area_id):
			_empty_timers[area_id] = unload_grace_sec


func step_streaming(delta: float) -> void:
	var expired: Array[String] = []
	for area_id in _empty_timers.keys():
		var remaining: float = float(_empty_timers[area_id]) - delta
		if remaining <= 0.0:
			expired.append(String(area_id))
		else:
			_empty_timers[area_id] = remaining
	for area_id in expired:
		unload_area(area_id)


func get_interested_peers(area_id: String, players_dict: Dictionary) -> Array[int]:
	# Interest filter: LAN entity RPCs only go to peers sharing this area.
	var result: Array[int] = []
	for peer_id in players_dict.keys():
		var pdata: Dictionary = players_dict[peer_id]
		if str(pdata.get("area_id", "")) == area_id:
			result.append(int(peer_id))
	return result


func _build_area(area_id: String) -> Node2D:
	if not _area_registry.has_area(area_id):
		push_error("AreaManager: unknown area_id '%s'" % area_id)
		return null
	var script: GDScript = _area_builder_script
	if script == null:
		script = load("res://scripts/world/area_builder.gd")
	return script.build_area(area_id, _area_registry)