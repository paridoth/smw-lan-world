class_name OverworldRouter
extends Node

## Sub-Map Router (M55) — manages multiple Overworld sub-maps ('main_overworld',
## 'star_road', 'special_world') plus Star Warp Tile transitions between them,
## so different players can browse DIFFERENT Overworld sub-maps independently.

const OVERWORLD_MAP_SCRIPT := preload("res://scripts/overworld/overworld_map.gd")

## Emitted when a peer physically crosses a Star Warp into another sub-map.
signal submap_changed(peer_id: int, from_map: String, to_map: String, target_node_id: String)

## map_id -> OverworldMap Node2D.
var maps: Dictionary = {}
## 'map_id:node_id' -> {target_map: String, target_node: String,
##                       required_stage: String, required_exit: String}
var star_warps: Dictionary = {}
## peer_id -> current map_id.
var player_submaps: Dictionary = {}


# ---------------------------------------------------------------- registration

## Registers an OverworldMap sub-map under `map_id`.
func register_map(map_id: String, map_node: Node2D) -> void:
	maps[map_id] = map_node

## Registers a Star Warp Tile at 'from_map:from_node' leading to
## 'to_map:to_node'. Optionally gated behind a WorldState exit unlock
## (required_stage / required_exit). When `bidirectional`, the reverse warp is
## registered too (ungated, so players can always warp back).
func register_star_warp(from_map: String, from_node: String, to_map: String, to_node: String,
		bidirectional: bool = true, required_stage: String = "", required_exit: String = "") -> void:
	star_warps[from_map + ":" + from_node] = {
		"target_map": to_map,
		"target_node": to_node,
		"required_stage": required_stage,
		"required_exit": required_exit,
	}
	if bidirectional:
		star_warps[to_map + ":" + to_node] = {
			"target_map": from_map,
			"target_node": from_node,
			"required_stage": "",
			"required_exit": "",
		}


# --------------------------------------------------------------- sub-map moves

## Moves `peer_id` onto sub-map `map_id` at `node_id`, detaching them from any
## previous sub-map's player_nodes. Returns false when the map/node is unknown.
func place_player_on_submap(peer_id: int, map_id: String, node_id: String) -> bool:
	if not maps.has(map_id):
		return false
	var target_map = maps[map_id]
	if not target_map.nodes.has(node_id):
		return false
	for key in maps:
		var map_node = maps[key]
		map_node.player_nodes.erase(peer_id)
	if not target_map.place_player(peer_id, node_id):
		return false
	player_submaps[peer_id] = map_id
	return true

## Returns the map_id the peer currently browses ('' when never placed).
func get_player_submap(peer_id: int) -> String:
	if not player_submaps.has(peer_id):
		return ""
	return String(player_submaps[peer_id])


# -------------------------------------------------------------- star warp tiles

## True when a Star Warp Tile exists at 'from_map:from_node' AND its unlock
## gate (required_stage / required_exit) is satisfied in `world_state`.
func can_use_star_warp(from_map: String, from_node: String, world_state: Node = null) -> bool:
	var warp: Dictionary = star_warps.get(from_map + ":" + from_node, {})
	if warp.is_empty():
		return false
	var required_stage := String(warp.get("required_stage", ""))
	if required_stage == "":
		return true
	if world_state == null:
		return false
	var exit_type := String(warp.get("required_exit", ""))
	if exit_type == "":
		exit_type = "normal"
	return bool(world_state.call("is_exit_unlocked", required_stage, exit_type))

## Attempts to move `peer_id` through the Star Warp Tile they are standing on.
## On success removes them from the old map's player_nodes, places them on the
## target sub-map at the target node, updates player_submaps and emits
## submap_changed; returns {'map_id': String, 'node_id': String}. Otherwise {}.
func try_star_warp(peer_id: int, world_state: Node = null) -> Dictionary:
	var from_map := get_player_submap(peer_id)
	if from_map == "" or not maps.has(from_map):
		return {}
	var old_map = maps[from_map]
	if not old_map.player_nodes.has(peer_id):
		return {}
	var from_node := String(old_map.player_nodes[peer_id])
	if not can_use_star_warp(from_map, from_node, world_state):
		return {}
	var warp: Dictionary = star_warps[from_map + ":" + from_node]
	var to_map := String(warp["target_map"])
	var to_node := String(warp["target_node"])
	if not maps.has(to_map):
		return {}
	var warp_target = maps[to_map]
	if not warp_target.nodes.has(to_node):
		return {}
	old_map.player_nodes.erase(peer_id)
	warp_target.place_player(peer_id, to_node)
	player_submaps[peer_id] = to_map
	emit_signal("submap_changed", peer_id, from_map, to_map, to_node)
	return {"map_id": to_map, "node_id": to_node}


# ------------------------------------------------------------ default layout

## Creates and registers the three default sub-maps with Star Road shortcuts:
##   main_overworld <-> star_road (ungated) and star_road <-> special_world
##   (special_world gated on the 'star_road_5' SECRET exit).
func build_default_submaps(parent: Node) -> void:
	var main_map := OVERWORLD_MAP_SCRIPT.new()
	main_map.map_id = "main_overworld"
	main_map.add_map_node("hub_meadow", "Hub Meadow", Vector2(120.0, 180.0), "", "hub", false, true)
	main_map.add_map_node("warp_tile", "Star Warp Tile", Vector2(300.0, 180.0), "", "star_warp", false, true)
	main_map.add_edge("hub_meadow", "warp_tile", "right", "", "", "path")

	var star_map := OVERWORLD_MAP_SCRIPT.new()
	star_map.map_id = "star_road"
	star_map.add_map_node("star_entry", "Star Road Entrance", Vector2(120.0, 120.0), "", "hub", false, true)
	star_map.add_map_node("secret_gate", "Special World Gate", Vector2(320.0, 120.0), "star_road_5", "secret_exit", true, true)
	star_map.add_edge("star_entry", "secret_gate", "right", "", "", "path")

	var special_map := OVERWORLD_MAP_SCRIPT.new()
	special_map.map_id = "special_world"
	special_map.add_map_node("special_gate", "Special World Gate", Vector2(120.0, 180.0), "", "hub", false, true)
	special_map.add_map_node("shattered_star", "Shattered Star", Vector2(320.0, 180.0), "", "stage")
	special_map.add_edge("special_gate", "shattered_star", "right", "", "", "path")

	for map_node in [main_map, star_map, special_map]:
		parent.add_child(map_node)
	register_map(main_map.map_id, main_map)
	register_map(star_map.map_id, star_map)
	register_map(special_map.map_id, special_map)

	# Star Road shortcuts (bidirectional).
	register_star_warp("main_overworld", "warp_tile", "star_road", "star_entry")
	register_star_warp("star_road", "secret_gate", "special_world", "special_gate",
			true, "star_road_5", "secret")
