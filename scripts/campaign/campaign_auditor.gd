extends RefCounted
class_name CampaignAuditor

## M68 — Automated campaign exit & graph-reachability audit.
## Two static passes keep the handcrafted campaign honest:
##   1) audit_all_stages()    — every manifest stage JSON must load, pass
##      StageLoader.validate_stage_data(), carry a valid 4-beat intent brief,
##      and instantiate + free cleanly.
##   2) audit_overworld_graph() — the directed overworld graph built from
##      CampaignManifest.WORLD_REGISTRY (+ STAR_ROAD_SHORTCUTS) must have no
##      dangling edges, be 100% BFS-reachable from ow_w1_1, expose a working
##      front door (ow_w7_final_castle), back door (ow_star_5), and the
##      Special World loop (Funky -> ow_w1_1).

const MANIFEST_SCRIPT: GDScript = preload("res://scripts/campaign/campaign_manifest.gd")
const LOADER_PATH := "res://scripts/world/stage_loader.gd"

# ------------------------------------------------------------------ stage audit

## Loads + validates + instantiates every registered campaign stage JSON.
static func audit_all_stages() -> Dictionary:
	var loader_script: GDScript = load(LOADER_PATH) as GDScript
	var errors: Array[String] = []
	var stage_count := 0
	var worlds_covered := 0
	var total_dragon_coins := 0
	var total_normal_exits := 0
	var total_secret_exits := 0

	if loader_script == null:
		return {
			"ok": false, "stage_count": 0, "worlds_covered": 0,
			"total_dragon_coins": 0, "total_normal_exits": 0,
			"total_secret_exits": 0,
			"errors": ["could not load stage_loader.gd"] as Array[String],
		}

	for key in MANIFEST_SCRIPT.WORLD_REGISTRY:
		var rows: Variant = MANIFEST_SCRIPT.WORLD_REGISTRY[key]
		if not (rows is Array) or (rows as Array).is_empty():
			continue
		worlds_covered += 1
		for row in rows:
			var rec: Dictionary = row as Dictionary
			var path := str(rec.get("file", ""))
			var data: Dictionary = loader_script.load_stage_json(path)
			if data.is_empty():
				errors.append("stage JSON failed to load/parse: " + path)
				continue

			var validate_errors: Array[String] = loader_script.validate_stage_data(data)
			for err in validate_errors:
				errors.append("%s: %s" % [path, str(err)])

			# 4-beat intent brief validation.
			var brief: Variant = data.get("intent_brief", {})
			if not (brief is Dictionary) or (brief as Dictionary).is_empty():
				errors.append(path + ": missing/empty intent_brief")
			else:
				var b: Dictionary = brief
				if str(b.get("mechanic_to_teach", "")).is_empty():
					errors.append(path + ": intent_brief.mechanic_to_teach empty")
				var beats: Variant = b.get("beat_sheet", null)
				if not (beats is Array) or (beats as Array).size() != 4:
					errors.append(path + ": intent_brief.beat_sheet must be a size-4 Array")
				if str(b.get("signature_set_piece", "")).is_empty():
					errors.append(path + ": intent_brief.signature_set_piece empty")
				if str(b.get("callback", "")).is_empty():
					errors.append(path + ": intent_brief.callback empty")

			# Full instantiation smoke test (build then free).
			var stage: Node2D = loader_script.instantiate_stage(data, Vector2.ZERO)
			if stage == null:
				errors.append(path + ": instantiate_stage returned null")
			else:
				stage.free()

			stage_count += 1
			var dc: Variant = data.get("dragon_coins", [])
			total_dragon_coins += int((dc as Array).size()) if dc is Array else 0
			if data.has("secret_exit") and (data["secret_exit"] is Dictionary) \
					and not (data["secret_exit"] as Dictionary).is_empty():
				total_secret_exits += 1
			else:
				total_normal_exits += 1

	var ok := errors.is_empty() and stage_count >= 65 and worlds_covered == 9
	return {
		"ok": ok,
		"stage_count": stage_count,
		"worlds_covered": worlds_covered,
		"total_dragon_coins": total_dragon_coins,
		"total_normal_exits": total_normal_exits,
		"total_secret_exits": total_secret_exits,
		"errors": errors,
	}

# ------------------------------------------------------------------ graph audit

## Builds the directed overworld adjacency map from the manifest: every
## stage's overworld_node -> edges, plus STAR_ROAD_SHORTCUTS (both directions
## when bidirectional; one-way star -> home otherwise).
static func _build_overworld_graph() -> Dictionary:
	var graph: Dictionary = {}
	for key in MANIFEST_SCRIPT.WORLD_REGISTRY:
		var rows: Variant = MANIFEST_SCRIPT.WORLD_REGISTRY[key]
		if not (rows is Array):
			continue
		for row in rows:
			var rec: Dictionary = row as Dictionary
			var node := str(rec.get("overworld_node", ""))
			if node == "":
				continue
			if not graph.has(node):
				graph[node] = [] as Array[String]
			var edges: Variant = rec.get("edges", [])
			if edges is Array:
				for e in edges:
					(graph[node] as Array[String]).append(str(e))

	for sc in MANIFEST_SCRIPT.STAR_ROAD_SHORTCUTS:
		var row: Dictionary = sc as Dictionary
		var star_node := str(row.get("star_node", ""))
		var home_node := str(row.get("home_node", ""))
		if not graph.has(star_node):
			graph[star_node] = [] as Array[String]
		if not graph.has(home_node):
			graph[home_node] = [] as Array[String]
		if star_node != "" and home_node != "":
			(graph[star_node] as Array[String]).append(home_node)
			if bool(row.get("bidirectional", false)):
				(graph[home_node] as Array[String]).append(star_node)
	return graph

## BFS over `graph` from `start`; returns the set of visited node ids.
static func _bfs_reachable(graph: Dictionary, start: String) -> Dictionary:
	var visited: Dictionary = {}
	if not graph.has(start):
		return visited
	var queue: Array[String] = [start]
	visited[start] = true
	while not queue.is_empty():
		var node: String = str(queue.pop_front())
		var edges: Variant = graph.get(node, [])
		if not (edges is Array):
			continue
		for next in edges:
			var nxt := str(next)
			if not visited.has(nxt):
				visited[nxt] = true
				queue.append(nxt)
	return visited

## Audits the full directed overworld graph for dangling edges, reachability,
## and the front/back/special door contracts.
static func audit_overworld_graph() -> Dictionary:
	var errors: Array[String] = []
	var graph := _build_overworld_graph()

	# Dangling edge check: every edge target must be a registered node.
	for node in graph:
		var edges: Variant = graph[node]
		if not (edges is Array):
			continue
		for next in edges:
			var nxt := str(next)
			if not graph.has(nxt):
				errors.append("dangling edge: %s -> %s" % [str(node), nxt])

	var start_node := "ow_w1_1"
	var visited := _bfs_reachable(graph, start_node)
	var unreachable: Array[String] = []
	for node in graph:
		if not visited.has(node):
			unreachable.append(str(node))
			errors.append("unreachable overworld node: %s" % str(node))

	# Front door check: a SECOND BFS over the graph WITHOUT Star Road shortcut
	# edges must still reach ow_w7_final_castle from ow_w1_1 — proving the
	# front-door main campaign route never depends on a Star Road hop.
	var main_only: Dictionary = {}
	for node in graph:
		main_only[node] = [] as Array[String]
	for key in MANIFEST_SCRIPT.WORLD_REGISTRY:
		var rows: Variant = MANIFEST_SCRIPT.WORLD_REGISTRY[key]
		if not (rows is Array):
			continue
		for row in rows:
			var rec: Dictionary = row as Dictionary
			var node := str(rec.get("overworld_node", ""))
			if not main_only.has(node):
				main_only[node] = [] as Array[String]
			var edges: Variant = rec.get("edges", [])
			if edges is Array:
				for e in edges:
					(main_only[node] as Array[String]).append(str(e))
	var main_visited := _bfs_reachable(main_only, start_node)
	var front_door_reachable := main_visited.has("ow_w7_final_castle")

	# Back door: ow_star_5 connects to both the Final Castle doorstep and Special 1.
	var back_door_connected := false
	var star5_edges_raw: Variant = graph.get("ow_star_5", [])
	if star5_edges_raw is Array:
		var star5_edges: Array = star5_edges_raw
		back_door_connected = star5_edges.has("ow_w7_final_castle") \
			and star5_edges.has("ow_special_1")

	# Special loop: Funky loops the party back to Yoshi's Island.
	var special_loop_connected := false
	var funky_edges_raw: Variant = graph.get("ow_special_8", [])
	if funky_edges_raw is Array:
		special_loop_connected = (funky_edges_raw as Array).has("ow_w1_1")

	if not front_door_reachable:
		errors.append("front door broken: ow_w7_final_castle unreachable from ow_w1_1")
	if not back_door_connected:
		errors.append("back door broken: ow_star_5 must reach ow_w7_final_castle and ow_special_1")
	if not special_loop_connected:
		errors.append("special loop broken: ow_special_8 must edge back to ow_w1_1")

	var node_count := graph.size()
	var reachable_count := visited.size()
	var ok := errors.is_empty() and node_count > 0 and node_count == reachable_count \
		and front_door_reachable and back_door_connected and special_loop_connected
	return {
		"ok": ok,
		"node_count": node_count,
		"reachable_count": reachable_count,
		"unreachable_nodes": unreachable,
		"dangling_edges": errors.filter(func(e: String) -> bool: return e.begins_with("dangling edge")) as Array[String],
		"front_door_reachable": front_door_reachable,
		"back_door_connected": back_door_connected,
		"special_loop_connected": special_loop_connected,
		"errors": errors,
	}

# ------------------------------------------------------------------ combined

## Runs both audits and returns the combined result.
static func run_full_audit() -> Dictionary:
	var stage_audit := audit_all_stages()
	var graph_audit := audit_overworld_graph()
	var errors: Array[String] = []
	for e in (stage_audit["errors"] as Array):
		errors.append("stage: " + str(e))
	for e in (graph_audit["errors"] as Array):
		errors.append("graph: " + str(e))
	return {
		"ok": bool(stage_audit["ok"]) and bool(graph_audit["ok"]),
		"stage_audit": stage_audit,
		"graph_audit": graph_audit,
		"errors": errors,
	}