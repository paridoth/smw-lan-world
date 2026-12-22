extends RefCounted
class_name CampaignManifest

## M59 — Ordered campaign stage registry for the handcrafted worlds.
## Each entry is a StageData manifest record: the on-disk JSON path plus the
## overworld graph metadata (node id + outgoing edges) so later milestones
## (M60-M68) can append Worlds 2-N and wire the LAN overworld cleanly.

const WORLD_1_STAGES: Array[Dictionary] = [
	{
		"stage_id": "w1_1",
		"display_name": "Yoshi Meadow 1",
		"biome": "meadow",
		"file": "res://data/campaign/w1/w1_1_yoshi_meadow.json",
		"overworld_node": "ow_w1_1",
		"edges": ["ow_w1_2"],
	},
	{
		"stage_id": "w1_2",
		"display_name": "Berry Hills",
		"biome": "meadow",
		"file": "res://data/campaign/w1/w1_2_berry_hills.json",
		"overworld_node": "ow_w1_2",
		"edges": ["ow_w1_3"],
	},
	{
		"stage_id": "w1_3",
		"display_name": "Meadow Bridges",
		"biome": "plains",
		"file": "res://data/campaign/w1/w1_3_bridge_run.json",
		"overworld_node": "ow_w1_3",
		"edges": ["ow_w1_4"],
	},
	{
		"stage_id": "w1_4",
		"display_name": "Pipe Garden",
		"biome": "meadow",
		"file": "res://data/campaign/w1/w1_4_pipe_garden.json",
		"overworld_node": "ow_w1_4",
		"edges": ["ow_w1_castle"],
	},
	{
		"stage_id": "w1_yellow_palace",
		"display_name": "Yellow Switch Palace",
		"biome": "meadow",
		"file": "res://data/campaign/w1/w1_yellow_palace.json",
		"overworld_node": "ow_w1_palace",
		"edges": ["ow_w1_5"],
		"is_secret": true,
	},
	{
		"stage_id": "w1_castle",
		"display_name": "Iggy Castle",
		"biome": "castle",
		"file": "res://data/campaign/w1/w1_castle_1.json",
		"overworld_node": "ow_w1_castle",
		"edges": ["ow_w2_1"],
	},
]

## Registry keyed by world number. M60-M68 append new worlds here without
## touching the accessor API below.
const WORLD_REGISTRY: Dictionary = {
	1: WORLD_1_STAGES,
}

## Returns deep-copied manifest records for `world_num` in play order.
static func get_world_stages(world_num: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rows: Variant = WORLD_REGISTRY.get(world_num, [])
	if rows is Array:
		for row in (rows as Array):
			out.append((row as Dictionary).duplicate(true))
	return out

## Returns every stage JSON path in the campaign, world by world.
static func get_all_stage_paths() -> Array[String]:
	var paths: Array[String] = []
	var world_keys: Array = WORLD_REGISTRY.keys()
	world_keys.sort()
	for world_num in world_keys:
		var rows: Array = WORLD_REGISTRY[world_num]
		for row in rows:
			paths.append(str((row as Dictionary).get("file", "")))
	return paths