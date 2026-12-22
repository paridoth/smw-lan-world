class_name OverworldMap
extends Node2D

## Interactive Overworld Map Engine (M52) — a node-and-path graph model of the
## SMW Overworld. Players travel between map nodes along typed edges; locked
## routes unlock as WorldState exit flags flip (normal/secret exits).

signal node_selected(node_id: String, stage_id: String)
signal player_moved_to_node(peer_id: int, node_id: String)
signal stage_entry_requested(peer_id: int, stage_id: String)

## Identifier for this map graph.
var map_id: String = "main_overworld"
## node_id -> {id, label, pos: Vector2, stage_id: String, node_type: String,
##              has_secret_exit: bool, unlocked_by_default: bool}
var nodes: Dictionary = {}
## Edge list: {from, to, dir, required_stage, required_exit, style}.
var edges: Array[Dictionary] = []
## peer_id -> current node_id.
var player_nodes: Dictionary = {}


# ------------------------------------------------------------- graph building

## Registers a single Overworld Map node.
func add_map_node(node_id: String, label: String, pos: Vector2, stage_id: String,
		node_type: String = "stage", has_secret: bool = false, unlocked_default: bool = false) -> void:
	nodes[node_id] = {
		"id": node_id,
		"label": label,
		"pos": pos,
		"stage_id": stage_id,
		"node_type": node_type,
		"has_secret_exit": has_secret,
		"unlocked_by_default": unlocked_default,
	}
	queue_redraw()

## Registers a directed path edge between two map nodes.
func add_edge(from_id: String, to_id: String, dir: String, required_stage: String = "",
		required_exit: String = "", style: String = "path") -> void:
	edges.append({
		"from": from_id,
		"to": to_id,
		"dir": dir,
		"required_stage": required_stage,
		"required_exit": required_exit,
		"style": style,
	})
	queue_redraw()

## Builds a starter SMW-style Overworld graph:
##   hub_meadow --right--> sunlit_plains            (always open)
##   sunlit_plains --right--> crystal_cavern        (requires sunlit_plains normal exit)
##   sunlit_plains --up--> sky_bridges              (requires sunlit_plains secret exit!)
func build_default_starter_graph() -> void:
	nodes.clear()
	edges.clear()
	player_nodes.clear()
	add_map_node("hub_meadow", "Hub Meadow", Vector2(80.0, 180.0), "", "hub", false, true)
	add_map_node("sunlit_plains", "Sunlit Plains", Vector2(240.0, 180.0), "sunlit_plains_1", "stage")
	add_map_node("crystal_cavern", "Crystal Cavern", Vector2(400.0, 180.0), "crystal_cavern_1", "fortress")
	add_map_node("sky_bridges", "Sky Bridges", Vector2(240.0, 80.0), "sky_bridges_1", "switch_palace")
	add_edge("hub_meadow", "sunlit_plains", "right", "", "", "path")
	add_edge("sunlit_plains", "crystal_cavern", "right", "sunlit_plains_1", "normal", "boulder")
	add_edge("sunlit_plains", "sky_bridges", "up", "sunlit_plains_1", "secret", "bridge")
	queue_redraw()


# ------------------------------------------------------------------- queries

## True when the edge's route requirement is satisfied. Free edges (no
## required_stage) are always unlocked.
func is_edge_unlocked(edge: Dictionary, world_state: Node = null) -> bool:
	if String(edge.get("required_stage", "")) == "":
		return true
	if world_state == null:
		return false
	var exit_type: String = String(edge.get("required_exit", ""))
	if exit_type == "":
		exit_type = "normal"
	return bool(world_state.call("is_exit_unlocked", String(edge["required_stage"]), exit_type))

## Returns {dir -> target_node_id} for all unlocked outgoing edges from
## node_id. Reverse directions of existing edges are also considered when
## they run the opposite direction.
func get_available_moves(node_id: String, world_state: Node = null) -> Dictionary:
	var moves: Dictionary = {}
	if not nodes.has(node_id):
		return moves
	for edge in edges:
		var from_id := String(edge["from"])
		var to_id := String(edge["to"])
		var dir := String(edge["dir"])
		if from_id == node_id:
			if is_edge_unlocked(edge, world_state):
				moves[dir] = to_id
		elif to_id == node_id and not moves.has(_opposite_dir(dir)):
			# Bidirectional traversal of an already-validated edge.
			if is_edge_unlocked(edge, world_state):
				moves[_opposite_dir(dir)] = from_id
	return moves

func _opposite_dir(dir: String) -> String:
	match dir:
		"left": return "right"
		"right": return "left"
		"up": return "down"
		"down": return "up"
	return dir


# ------------------------------------------------------------------ movement

## Places `peer_id` on `node_id`. Returns false when the node is unknown.
func place_player(peer_id: int, node_id: String) -> bool:
	if not nodes.has(node_id):
		return false
	player_nodes[peer_id] = node_id
	return true

## Moves `peer_id` in `dir` if that route is unlocked. Returns the target
## node id, or '' when the move is blocked/unknown.
func try_move_player(peer_id: int, dir: String, world_state: Node = null) -> String:
	if not player_nodes.has(peer_id):
		return ""
	var current := String(player_nodes[peer_id])
	var moves := get_available_moves(current, world_state)
	if not moves.has(dir):
		return ""
	var target := String(moves[dir])
	player_nodes[peer_id] = target
	emit_signal("player_moved_to_node", peer_id, target)
	queue_redraw()
	return target

## Requests entry to the stage hosted on `peer_id`'s current node. Emits
## stage_entry_requested and returns the stage id ('' when none).
func request_enter_current_stage(peer_id: int) -> String:
	if not player_nodes.has(peer_id):
		return ""
	var node_data: Dictionary = nodes[String(player_nodes[peer_id])]
	var stage_id := String(node_data.get("stage_id", ""))
	if stage_id == "":
		return ""
	emit_signal("stage_entry_requested", peer_id, stage_id)
	return stage_id


# -------------------------------------------------------------------- render

func _draw() -> void:
	# Edges first (beneath nodes).
	for edge in edges:
		if not nodes.has(String(edge["from"])) or not nodes.has(String(edge["to"])):
			continue
		var a: Vector2 = nodes[String(edge["from"])]["pos"]
		var b: Vector2 = nodes[String(edge["to"])]["pos"]
		var color := Color(0.35, 0.35, 0.4, 0.5)
		if is_edge_unlocked(edge, get_tree().root.get_node_or_null("WorldState")):
			color = Color(0.85, 0.75, 0.3, 1.0)
			draw_line(a, b, color, 2.0)
		else:
			_draw_dashed_line(a, b, color, 1.0, 4.0, 4.0)
	# Nodes on top.
	for key in nodes:
		var data: Dictionary = nodes[key]
		var pos: Vector2 = data["pos"]
		var node_type := String(data["node_type"])
		var color := Color(0.9, 0.85, 0.2) # yellow: stage
		if bool(data["has_secret_exit"]):
			color = Color(0.85, 0.2, 0.2) # red: secret exit node
		elif node_type == "switch_palace" or node_type == "star_warp":
			color = Color(0.3, 0.45, 0.9) # blue: switch palace / star warp
		draw_circle(pos, 8.0, color)
		draw_circle(pos, 8.0, Color.BLACK, false, 1.5)

func _draw_dashed_line(from: Vector2, to: Vector2, color: Color, width: float, dash_len: float, gap_len: float) -> void:
	var delta := to - from
	var length := delta.length()
	if length <= 0.0:
		return
	var dir := delta / length
	var t := 0.0
	while t < length:
		var end_t := minf(t + dash_len, length)
		draw_line(from + dir * t, from + dir * end_t, color, width)
		t = end_t + gap_len