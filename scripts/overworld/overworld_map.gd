class_name OverworldMap
extends Node2D

## Interactive Overworld Map Engine (M52) — a node-and-path graph model of the
## SMW Overworld. Players travel between map nodes along typed edges; locked
## routes unlock as WorldState exit flags flip (normal/secret exits).

signal node_selected(node_id: String, stage_id: String)
signal player_moved_to_node(peer_id: int, node_id: String)
signal stage_entry_requested(peer_id: int, stage_id: String)
signal friend_warp_requested(from_peer_id: int, target_peer_id: int, target_stage_id: String)
signal unlock_animation_started(edge_key: String, style: String)
signal unlock_animation_finished(edge_key: String, style: String)

## Seconds a rising bridge / exploding boulder / emerging path animation takes.
const UNLOCK_ANIM_DURATION: float = 0.9

## edge_key ('from->to') -> {from: String, to: String, style: String,
##                           progress: float (0..1), duration: float}
var active_unlock_anims: Dictionary = {}

## Identifier for this map graph.
var map_id: String = "main_overworld"
## node_id -> {id, label, pos: Vector2, stage_id: String, node_type: String,
##              has_secret_exit: bool, unlocked_by_default: bool}
var nodes: Dictionary = {}
## Edge list: {from, to, dir, required_stage, required_exit, style}.
var edges: Array[Dictionary] = []
## peer_id -> current node_id.
var player_nodes: Dictionary = {}
## peer_id -> {name: String, color: Color, node_id: String, stage_id: String,
##             in_stage: bool, pos: Vector2}
var friend_pins: Dictionary = {}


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


# ------------------------------------------------------- unlock animations

## Connects `ws.exit_unlocked` so ANY friend clearing a stage or secret exit
## automatically plays the rising bridge / exploding boulder / emerging path
## animation for every newly-unlocked matching edge.
func bind_world_state(ws: Node) -> void:
	if ws == null:
		return
	var callback := Callable(self, "_on_world_exit_unlocked")
	if not ws.is_connected("exit_unlocked", callback):
		ws.connect("exit_unlocked", callback)

## WorldState.exit_unlocked handler: starts unlock animations for all edges
## gated by this stage/exit combination.
func _on_world_exit_unlocked(stage_id: String, exit_type: String, _peer_id: int) -> void:
	for edge in edges:
		if String(edge.get("required_stage", "")) != stage_id:
			continue
		var required_exit := String(edge.get("required_exit", ""))
		if required_exit == "" or required_exit == exit_type:
			start_unlock_animation(edge)

## Registers a rising-bridge / exploding-boulder / emerging-path animation for
## `edge`. Returns the edge key ('from->to').
func start_unlock_animation(edge: Dictionary) -> String:
	var from_id := String(edge["from"])
	var to_id := String(edge["to"])
	var style := String(edge.get("style", "path"))
	var edge_key := from_id + "->" + to_id
	active_unlock_anims[edge_key] = {
		"from": from_id,
		"to": to_id,
		"style": style,
		"progress": 0.0,
		"duration": UNLOCK_ANIM_DURATION,
	}
	emit_signal("unlock_animation_started", edge_key, style)
	queue_redraw()
	return edge_key

## Advances every active unlock animation by `delta` seconds; finished
## animations are removed and emit unlock_animation_finished.
func step_unlock_animations(delta: float) -> void:
	if active_unlock_anims.is_empty():
		return
	var any_active := false
	for key in active_unlock_anims.keys():
		var anim: Dictionary = active_unlock_anims[key]
		var duration := maxf(float(anim["duration"]), 0.0001)
		anim["progress"] = float(anim["progress"]) + delta / duration
		if float(anim["progress"]) >= 1.0:
			active_unlock_anims.erase(key)
			emit_signal("unlock_animation_finished", String(key), String(anim["style"]))
		else:
			any_active = true
	if any_active:
		queue_redraw()

## Visual reveal progress (0..1) for `edge`: animating progress while its
## unlock animation plays, 1.0 once unlocked, 0.0 while still locked.
func get_edge_reveal_progress(edge: Dictionary, world_state: Node = null) -> float:
	var edge_key := String(edge["from"]) + "->" + String(edge["to"])
	if active_unlock_anims.has(edge_key):
		var anim: Dictionary = active_unlock_anims[edge_key]
		return clampf(float(anim["progress"]), 0.0, 1.0)
	if is_edge_unlocked(edge, world_state):
		return 1.0
	return 0.0

func _process(delta: float) -> void:
	step_unlock_animations(delta)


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


# ------------------------------------------------------------- friend pins

## Returns the node_id whose 'stage_id' matches `stage_id`, or '' if none.
func find_node_for_stage(stage_id: String) -> String:
	for key in nodes:
		var data: Dictionary = nodes[key]
		if String(data["stage_id"]) == stage_id:
			return String(data["id"])
	return ""

## Rebuilds friend_pins from a NetworkManager.players style dict
## ({peer_id -> {name, color, area_id, ...}}). Peers physically on the map
## pin at their node (in_stage = false); peers inside a stage pin pulsing on
## that stage's map node (in_stage = true).
func sync_friend_pins(players_dict: Dictionary) -> void:
	friend_pins.clear()
	for key in players_dict:
		var peer_id := int(key)
		var info: Dictionary = players_dict[key]
		var node_id := ""
		var in_stage := false
		if player_nodes.has(peer_id):
			node_id = String(player_nodes[peer_id])
		else:
			var area_id := String(info.get("area_id", ""))
			if area_id != "":
				node_id = find_node_for_stage(area_id)
				if node_id == "" and nodes.has(area_id):
					node_id = String(nodes[area_id]["id"])
			if node_id != "":
				in_stage = true
		if node_id == "":
			continue
		var node_data: Dictionary = nodes[node_id]
		friend_pins[peer_id] = {
			"name": String(info.get("name", "Player")),
			"color": info.get("color", Color.WHITE) as Color,
			"node_id": node_id,
			"stage_id": String(node_data["stage_id"]),
			"in_stage": in_stage,
			"pos": Vector2(node_data["pos"]),
		}
	queue_redraw()

func get_friend_pin(peer_id: int) -> Dictionary:
	return friend_pins.get(peer_id, {})

## Warps the local peer's map node onto the target friend's node. Emits
## friend_warp_requested and asks `network_manager` for a real area warp when
## possible. Returns false when party rules forbid it or the pin is unknown.
func request_warp_to_friend_on_map(local_peer_id: int, target_peer_id: int,
		party_rules: Dictionary, network_manager: Node = null) -> bool:
	if not bool(party_rules.get("allow_warp_to_friend", true)):
		return false
	if target_peer_id == local_peer_id or not friend_pins.has(target_peer_id):
		return false
	var pin: Dictionary = friend_pins[target_peer_id]
	var target_node := String(pin["node_id"])
	var target_stage_id := String(pin["stage_id"])
	if not place_player(local_peer_id, target_node):
		return false
	if network_manager != null and network_manager.has_method("request_area_warp") \
			and target_stage_id != "":
		network_manager.call("request_area_warp", target_stage_id, "default")
	emit_signal("friend_warp_requested", local_peer_id, target_peer_id, target_stage_id)
	queue_redraw()
	return true


# -------------------------------------------------------------------- render

func _draw() -> void:
	# Edges first (beneath nodes).
	for edge in edges:
		if not nodes.has(String(edge["from"])) or not nodes.has(String(edge["to"])):
			continue
		var a: Vector2 = nodes[String(edge["from"])]["pos"]
		var b: Vector2 = nodes[String(edge["to"])]["pos"]
		var edge_key := String(edge["from"]) + "->" + String(edge["to"])
		if active_unlock_anims.has(edge_key):
			_draw_animating_edge(a, b, active_unlock_anims[edge_key])
			continue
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
	_draw_friend_pins()

## Draws a partially revealed edge during its unlock animation: the route is
## drawn up to lerp(a, b, progress) with a bright spark at the leading tip.
## Style flavor: 'bridge' draws rising planks, 'boulder' a bursting flash,
## 'path' a glowing line.
func _draw_animating_edge(from: Vector2, to: Vector2, anim: Dictionary) -> void:
	var progress := clampf(float(anim["progress"]), 0.0, 1.0)
	var tip := from.lerp(to, progress)
	var style := String(anim["style"])
	match style:
		"bridge":
			draw_line(from, tip, Color(0.65, 0.45, 0.25, 1.0), 3.0)
			var dir := (to - from).normalized()
			var perp := dir.orthogonal()
			# Rising planks trailing behind the leading tip.
			var plank_count := int(progress * 8.0)
			for i in range(1, plank_count + 1):
				var t := float(i) / 8.0
				if t > progress:
					break
				var center := from.lerp(to, t)
				draw_line(center - perp * 4.0, center + perp * 4.0, Color(0.5, 0.32, 0.18, 1.0), 2.0)
		"boulder":
			draw_line(from, tip, Color(0.85, 0.75, 0.3, 1.0), 2.0)
			# Bursting flash at the leading tip.
			var burst := 4.0 + 6.0 * sin(progress * PI)
			draw_circle(tip, burst, Color(1.0, 0.9, 0.5, 0.8))
		"path":
			# Glowing emerging path.
			draw_line(from, tip, Color(0.95, 0.9, 0.6, 0.35), 5.0)
			draw_line(from, tip, Color(1.0, 1.0, 0.85, 0.9), 1.5)
		_:
			draw_line(from, tip, Color(0.9, 0.85, 0.4, 1.0), 2.0)
	# Bright spark circle at the leading tip of every animating edge.
	draw_circle(tip, 3.0, Color(1.0, 1.0, 0.9, 0.9))

func _draw_friend_pins() -> void:
	# Group pins per node so multiple friends sharing a node get radial offsets.
	var per_node: Dictionary = {}
	for key in friend_pins:
		var pin: Dictionary = friend_pins[key]
		var node_id := String(pin["node_id"])
		if not per_node.has(node_id):
			per_node[node_id] = []
		(per_node[node_id] as Array).append(pin)
	for key in per_node:
		var pins: Array = per_node[key]
		var count := pins.size()
		for i in range(count):
			var pin: Dictionary = pins[i]
			var pos: Vector2 = pin["pos"]
			if count > 1:
				var angle := TAU * float(i) / float(count)
				pos = pos + Vector2.RIGHT.rotated(angle) * 6.0
			if bool(pin["in_stage"]):
				var pulse := 0.5 + 0.5 * sin(float(Engine.get_frames_drawn()) * 0.15)
				var pin_color: Color = pin["color"] as Color
				pin_color.a = 0.35
				draw_circle(pos, 12.0 + pulse * 3.0, pin_color, false, 2.0)
			draw_circle(pos, 4.0, pin["color"])
			draw_circle(pos, 4.0, Color.BLACK, false, 1.0)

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