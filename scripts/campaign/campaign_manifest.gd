extends RefCounted
class_name CampaignManifest

## M59 — Ordered campaign stage registry for the handcrafted worlds.
## M60 appended World 2. Each entry is a StageData manifest record: the
## on-disk JSON path plus the overworld graph metadata (node id + outgoing
## edges) so later milestones (M61-M68) can append Worlds 3-N and wire the
## LAN overworld cleanly.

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
		"edges": ["ow_w1_castle", "ow_w1_palace"],
	},
	{
		"stage_id": "w1_yellow_palace",
		"display_name": "Yellow Switch Palace",
		"biome": "meadow",
		"file": "res://data/campaign/w1/w1_yellow_palace.json",
		"overworld_node": "ow_w1_palace",
		"edges": ["ow_w1_castle"],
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

const WORLD_2_STAGES: Array[Dictionary] = [
	{
		"stage_id": "w2_1_donut_plains",
		"display_name": "Donut Plains 1",
		"biome": "plains",
		"file": "res://data/campaign/w2/w2_1_donut_plains.json",
		"overworld_node": "ow_w2_1",
		"edges": ["ow_w2_2"],
	},
	{
		"stage_id": "w2_2_donut_subterranean",
		"display_name": "Donut Caverns",
		"biome": "cavern",
		"file": "res://data/campaign/w2/w2_2_donut_subterranean.json",
		"overworld_node": "ow_w2_2",
		"edges": ["ow_w2_3"],
	},
	{
		"stage_id": "w2_3_donut_bridges",
		"display_name": "Highland Bridges",
		"biome": "sky",
		"file": "res://data/campaign/w2/w2_3_donut_bridges.json",
		"overworld_node": "ow_w2_3",
		"edges": ["ow_w2_ghost", "ow_w2_secret", "ow_w2_5"],
	},
	{
		"stage_id": "w2_ghost_house_1",
		"display_name": "Donut Ghost House",
		"biome": "ghost",
		"file": "res://data/campaign/w2/w2_ghost_house_1.json",
		"overworld_node": "ow_w2_ghost",
		"edges": ["ow_w2_5"],
	},
	{
		"stage_id": "w2_4_donut_secret",
		"display_name": "Top Secret Sanctuary",
		"biome": "meadow",
		"file": "res://data/campaign/w2/w2_4_donut_secret.json",
		"overworld_node": "ow_w2_secret",
		"edges": ["ow_w2_5"],
		"is_secret": true,
	},
	{
		"stage_id": "w2_5_donut_chasm",
		"display_name": "Donut Ridge",
		"biome": "plains",
		"file": "res://data/campaign/w2/w2_5_donut_chasm.json",
		"overworld_node": "ow_w2_5",
		"edges": ["ow_w2_castle", "ow_w2_palace"],
	},
	{
		"stage_id": "w2_green_palace",
		"display_name": "Green Switch Palace",
		"biome": "plains",
		"file": "res://data/campaign/w2/w2_green_palace.json",
		"overworld_node": "ow_w2_palace",
		"edges": ["ow_w2_castle"],
		"is_secret": true,
	},
	{
		"stage_id": "w2_castle_2",
		"display_name": "Morton Castle",
		"biome": "castle",
		"file": "res://data/campaign/w2/w2_castle_2.json",
		"overworld_node": "ow_w2_castle",
		"edges": ["ow_w3_1"],
	},
]

const WORLD_3_STAGES: Array[Dictionary] = [
	{
		"stage_id": "w3_1_vanilla_dome",
		"display_name": "Vanilla Dome 1",
		"biome": "cavern",
		"file": "res://data/campaign/w3/w3_1_vanilla_dome.json",
		"overworld_node": "ow_w3_1",
		"edges": ["ow_w3_2"],
	},
	{
		"stage_id": "w3_2_crystal_lake",
		"display_name": "Crystal Lake",
		"biome": "water",
		"file": "res://data/campaign/w3/w3_2_crystal_lake.json",
		"overworld_node": "ow_w3_2",
		"edges": ["ow_w3_3"],
	},
	{
		"stage_id": "w3_3_lava_raft",
		"display_name": "Magma Crossing",
		"biome": "cavern",
		"file": "res://data/campaign/w3/w3_3_lava_raft.json",
		"overworld_node": "ow_w3_3",
		"edges": ["ow_w3_4"],
	},
	{
		"stage_id": "w3_4_sky_bridge",
		"display_name": "Vanilla Highroad",
		"biome": "sky",
		"file": "res://data/campaign/w3/w3_4_sky_bridge.json",
		"overworld_node": "ow_w3_4",
		"edges": ["ow_w3_5", "ow_w3_palace"],
	},
	{
		"stage_id": "w3_5_secret_cavern",
		"display_name": "Vanilla Secret",
		"biome": "cavern",
		"file": "res://data/campaign/w3/w3_5_secret_cavern.json",
		"overworld_node": "ow_w3_5",
		"edges": ["ow_w3_fortress"],
	},
	{
		"stage_id": "w3_fortress_1",
		"display_name": "Vanilla Fortress",
		"biome": "castle",
		"file": "res://data/campaign/w3/w3_fortress_1.json",
		"overworld_node": "ow_w3_fortress",
		"edges": ["ow_w3_castle"],
	},
	{
		"stage_id": "w3_red_palace",
		"display_name": "Red Switch Palace",
		"biome": "cavern",
		"file": "res://data/campaign/w3/w3_red_palace.json",
		"overworld_node": "ow_w3_palace",
		"edges": ["ow_w3_fortress"],
		"is_secret": true,
	},
	{
		"stage_id": "w3_castle_3",
		"display_name": "Lemmy Castle",
		"biome": "castle",
		"file": "res://data/campaign/w3/w3_castle_3.json",
		"overworld_node": "ow_w3_castle",
		"edges": ["ow_w4_1"],
	},
]

const WORLD_4_STAGES: Array[Dictionary] = [
	{
		"stage_id": "w4_1_butter_bridge",
		"display_name": "Butter Bridge 1",
		"biome": "sky",
		"file": "res://data/campaign/w4/w4_1_butter_bridge.json",
		"overworld_node": "ow_w4_1",
		"edges": ["ow_w4_2"],
	},
	{
		"stage_id": "w4_2_cheese_bridge",
		"display_name": "Cheese Bridge",
		"biome": "sky",
		"file": "res://data/campaign/w4/w4_2_cheese_bridge.json",
		"overworld_node": "ow_w4_2",
		"edges": ["ow_w4_3", "ow_w4_5"],
	},
	{
		"stage_id": "w4_3_cookie_mountain",
		"display_name": "Cookie Mountain",
		"biome": "plains",
		"file": "res://data/campaign/w4/w4_3_cookie_mountain.json",
		"overworld_node": "ow_w4_3",
		"edges": ["ow_w4_4"],
	},
	{
		"stage_id": "w4_4_butter_bridge_2",
		"display_name": "Skyway Gauntlet",
		"biome": "sky",
		"file": "res://data/campaign/w4/w4_4_butter_bridge_2.json",
		"overworld_node": "ow_w4_4",
		"edges": ["ow_w4_fortress"],
	},
	{
		"stage_id": "w4_5_soda_lake",
		"display_name": "Soda Lake",
		"biome": "water",
		"file": "res://data/campaign/w4/w4_5_soda_lake.json",
		"overworld_node": "ow_w4_5",
		"edges": ["ow_w4_fortress"],
	},
	{
		"stage_id": "w4_sky_fortress",
		"display_name": "Sky Fortress",
		"biome": "castle",
		"file": "res://data/campaign/w4/w4_sky_fortress.json",
		"overworld_node": "ow_w4_fortress",
		"edges": ["ow_w4_castle"],
	},
	{
		"stage_id": "w4_castle_4",
		"display_name": "Ludwig Castle",
		"biome": "castle",
		"file": "res://data/campaign/w4/w4_castle_4.json",
		"overworld_node": "ow_w4_castle",
		"edges": ["ow_w5_1"],
	},
]

## M63 — World 5 models the Forest of Illusion's iconic overworld loop:
## normal exits cycle w5_1 -> w5_2 -> w5_3 -> w5_4 -> back to ow_w5_1, while
## each stage's JSON secret_exit breaks out to a side route (Ghost House,
## Blue Switch Palace, Forest Secret Area) or straight into Roy Castle,
## which carries the campaign onward to World 6.
const WORLD_5_STAGES: Array[Dictionary] = [
	{
		"stage_id": "w5_1_forest_1",
		"display_name": "Forest of Illusion 1",
		"biome": "meadow",
		"file": "res://data/campaign/w5/w5_1_forest_1.json",
		"overworld_node": "ow_w5_1",
		"edges": ["ow_w5_2", "ow_w5_ghost_house"],
	},
	{
		"stage_id": "w5_2_forest_lake",
		"display_name": "Forest Lake",
		"biome": "water",
		"file": "res://data/campaign/w5/w5_2_forest_lake.json",
		"overworld_node": "ow_w5_2",
		"edges": ["ow_w5_3", "ow_w5_blue_palace"],
	},
	{
		"stage_id": "w5_3_forest_hollow",
		"display_name": "Hollow Woods",
		"biome": "meadow",
		"file": "res://data/campaign/w5/w5_3_forest_hollow.json",
		"overworld_node": "ow_w5_3",
		"edges": ["ow_w5_4", "ow_w5_secret"],
	},
	{
		"stage_id": "w5_4_forest_canopy",
		"display_name": "Canopy Run",
		"biome": "plains",
		"file": "res://data/campaign/w5/w5_4_forest_canopy.json",
		"overworld_node": "ow_w5_4",
		"edges": ["ow_w5_1", "ow_w5_castle"],
	},
	{
		"stage_id": "w5_ghost_house_2",
		"display_name": "Forest Ghost House",
		"biome": "ghost",
		"file": "res://data/campaign/w5/w5_ghost_house_2.json",
		"overworld_node": "ow_w5_ghost_house",
		"edges": ["ow_w5_4"],
		"is_secret": true,
	},
	{
		"stage_id": "w5_blue_palace",
		"display_name": "Blue Switch Palace",
		"biome": "meadow",
		"file": "res://data/campaign/w5/w5_blue_palace.json",
		"overworld_node": "ow_w5_blue_palace",
		"edges": ["ow_w5_3"],
		"is_secret": true,
	},
	{
		"stage_id": "w5_5_forest_secret",
		"display_name": "Forest Secret Area",
		"biome": "sky",
		"file": "res://data/campaign/w5/w5_5_forest_secret.json",
		"overworld_node": "ow_w5_secret",
		"edges": ["ow_w5_4"],
		"is_secret": true,
	},
	{
		"stage_id": "w5_castle_5",
		"display_name": "Roy Castle",
		"biome": "castle",
		"file": "res://data/campaign/w5/w5_castle_5.json",
		"overworld_node": "ow_w5_castle",
		"edges": ["ow_w6_1"],
	},
]

## M64 — World 6 is the Chocolate Island gauntlet. The main route chains
## ow_w6_1 -> ... -> ow_w6_castle -> ow_w7_1, while w6_2's JSON secret exit
## (hidden key + cliff keyhole) breaks out to the ow_w6_5 bonus cavern, which
## shortcuts STRAIGHT past the fortress into Wendy Castle's doorstep.
const WORLD_6_STAGES: Array[Dictionary] = [
	{
		"stage_id": "w6_1_choco_island",
		"display_name": "Chocolate Crags 1",
		"biome": "plains",
		"file": "res://data/campaign/w6/w6_1_choco_island_1.json",
		"overworld_node": "ow_w6_1",
		"edges": ["ow_w6_2"],
	},
	{
		"stage_id": "w6_2_choco_dynamic",
		"display_name": "Chocolate Shifting Sands",
		"biome": "plains",
		"file": "res://data/campaign/w6/w6_2_choco_dynamic.json",
		"overworld_node": "ow_w6_2",
		"edges": ["ow_w6_3", "ow_w6_5"],
	},
	{
		"stage_id": "w6_3_choco_canyon",
		"display_name": "Cocoa Canyon",
		"biome": "sky",
		"file": "res://data/campaign/w6/w6_3_choco_canyon.json",
		"overworld_node": "ow_w6_3",
		"edges": ["ow_w6_4"],
	},
	{
		"stage_id": "w6_4_choco_cavern",
		"display_name": "Fudge Depths",
		"biome": "cavern",
		"file": "res://data/campaign/w6/w6_4_choco_cavern.json",
		"overworld_node": "ow_w6_4",
		"edges": ["ow_w6_fortress"],
	},
	{
		"stage_id": "w6_5_choco_secret",
		"display_name": "Chocolate Secret",
		"biome": "cavern",
		"file": "res://data/campaign/w6/w6_5_choco_secret.json",
		"overworld_node": "ow_w6_5",
		"edges": ["ow_w6_castle"],
		"is_secret": true,
	},
	{
		"stage_id": "w6_fortress",
		"display_name": "Chocolate Fortress",
		"biome": "castle",
		"file": "res://data/campaign/w6/w6_fortress_2.json",
		"overworld_node": "ow_w6_fortress",
		"edges": ["ow_w6_castle"],
	},
	{
		"stage_id": "w6_castle_6",
		"display_name": "Wendy Castle",
		"biome": "castle",
		"file": "res://data/campaign/w6/w6_castle_6.json",
		"overworld_node": "ow_w6_castle",
		"edges": ["ow_w7_1"],
	},
]

## M65 — World 7 is the subterranean climax: Valley of Bowser's five stages
## plus Ghost House 3, Fortress 3, and the Final Castle. The FRONT DOOR route
## chains ow_w7_1 -> ow_w7_ghost (Ghost House) -> ow_w7_fortress -> ow_w7_4 ->
## ow_w7_larry -> ow_w7_final_castle, while BACK DOOR shortcuts ride on JSON
## secret exits: w7_2's keyhole drops into Valley Fortress and w7_4's fissure
## keyhole opens straight onto Bowser's doorstep.
const WORLD_7_STAGES: Array[Dictionary] = [
	{
		"stage_id": "w7_1_valley_1",
		"display_name": "Valley of Bowser 1",
		"biome": "cavern",
		"file": "res://data/campaign/w7/w7_1_valley_1.json",
		"overworld_node": "ow_w7_1",
		"edges": ["ow_w7_ghost", "ow_w7_2"],
	},
	{
		"stage_id": "w7_ghost_house_3",
		"display_name": "Valley Ghost House",
		"biome": "ghost",
		"file": "res://data/campaign/w7/w7_ghost_house_3.json",
		"overworld_node": "ow_w7_ghost",
		"edges": ["ow_w7_fortress"],
	},
	{
		"stage_id": "w7_2_valley_2",
		"display_name": "Shifting Cavern",
		"biome": "cavern",
		"file": "res://data/campaign/w7/w7_2_valley_2.json",
		"overworld_node": "ow_w7_2",
		"edges": ["ow_w7_3", "ow_w7_fortress"],
	},
	{
		"stage_id": "w7_3_valley_3",
		"display_name": "Valley Chasm",
		"biome": "cavern",
		"file": "res://data/campaign/w7/w7_3_valley_3.json",
		"overworld_node": "ow_w7_3",
		"edges": ["ow_w7_4"],
	},
	{
		"stage_id": "w7_4_valley_4",
		"display_name": "Lava Vault",
		"biome": "cavern",
		"file": "res://data/campaign/w7/w7_4_valley_4.json",
		"overworld_node": "ow_w7_4",
		"edges": ["ow_w7_larry", "ow_w7_final_castle"],
	},
	{
		"stage_id": "w7_5_larry_castle",
		"display_name": "Larry Castle",
		"biome": "castle",
		"file": "res://data/campaign/w7/w7_5_larry_castle.json",
		"overworld_node": "ow_w7_larry",
		"edges": ["ow_w7_final_castle"],
	},
	{
		"stage_id": "w7_fortress_3",
		"display_name": "Valley Fortress",
		"biome": "castle",
		"file": "res://data/campaign/w7/w7_fortress_3.json",
		"overworld_node": "ow_w7_fortress",
		"edges": ["ow_w7_4"],
	},
	{
		"stage_id": "w7_final_castle",
		"display_name": "Bowser Final Castle",
		"biome": "castle",
		"file": "res://data/campaign/w7/w7_final_castle.json",
		"overworld_node": "ow_w7_final_castle",
		"edges": [],
	},
]

## M66 — World 8 is Star Road itself: five celestial stages chained ONLY
## through their JSON secret exits (star_road_N -> star_road_N+1), with
## star_road_5's secret exit unlocking the Special World. Every stage also
## carries a bidirectional overworld shortcut back into the main campaign
## (see STAR_ROAD_SHORTCUTS below).
const STAR_ROAD_STAGES: Array[Dictionary] = [
	{
		"stage_id": "star_road_1",
		"display_name": "Star World 1",
		"biome": "star",
		"file": "res://data/campaign/star/star_road_1.json",
		"overworld_node": "ow_star_1",
		"edges": ["ow_star_2"],
	},
	{
		"stage_id": "star_road_2",
		"display_name": "Star World 2",
		"biome": "water",
		"file": "res://data/campaign/star/star_road_2.json",
		"overworld_node": "ow_star_2",
		"edges": ["ow_star_3"],
	},
	{
		"stage_id": "star_road_3",
		"display_name": "Star World 3",
		"biome": "star",
		"file": "res://data/campaign/star/star_road_3.json",
		"overworld_node": "ow_star_3",
		"edges": ["ow_star_4"],
	},
	{
		"stage_id": "star_road_4",
		"display_name": "Star World 4",
		"biome": "star",
		"file": "res://data/campaign/star/star_road_4.json",
		"overworld_node": "ow_star_4",
		"edges": ["ow_star_5"],
	},
	{
		"stage_id": "star_road_5",
		"display_name": "Star World 5",
		"biome": "star",
		"file": "res://data/campaign/star/star_road_5.json",
		"overworld_node": "ow_star_5",
		"edges": ["ow_special_1"],
	},
]

## M66 — Bidirectional world shortcuts: each Star Road node is two-way
## linked with a main-campaign overworld node so teams can hop between
## Star Road and Worlds 2-7 (and the Final Castle doorstep) in either
## direction. star_road_5 additionally gates the Special World door.
const STAR_ROAD_SHORTCUTS: Array[Dictionary] = [
	{
		"id": "star_w2",
		"star_node": "ow_star_1",
		"home_node": "ow_w2_secret",
		"home_world": 2,
		"bidirectional": true,
	},
	{
		"id": "star_w3",
		"star_node": "ow_star_2",
		"home_node": "ow_w3_5",
		"home_world": 3,
		"bidirectional": true,
	},
	{
		"id": "star_w4",
		"star_node": "ow_star_3",
		"home_node": "ow_w4_5",
		"home_world": 4,
		"bidirectional": true,
	},
	{
		"id": "star_w5",
		"star_node": "ow_star_4",
		"home_node": "ow_w5_5",
		"home_world": 5,
		"bidirectional": true,
	},
	{
		"id": "star_w7",
		"star_node": "ow_star_5",
		"home_node": "ow_w7_final_castle",
		"home_world": 7,
		"bidirectional": true,
	},
	{
		"id": "star_special_gate",
		"star_node": "ow_star_5",
		"home_node": "ow_special_1",
		"home_world": 0,
		"bidirectional": false,
	},
]

## M67 — World 9 is the Special World: SMW's eight expert stages, unlocked
## via Star World 5's secret exit. The overworld chain runs ow_special_1 ->
## ... -> ow_special_8, and clearing Funky (ow_special_8) loops the party
## back to Yoshi's Island's doorstep (ow_w1_1) — its reward is the permanent
## Autumn Overworld palette, not another door.
const SPECIAL_WORLD_STAGES: Array[Dictionary] = [
	{
		"stage_id": "special_1_gnarly",
		"display_name": "Gnarly",
		"biome": "special",
		"file": "res://data/campaign/special/special_1_gnarly.json",
		"overworld_node": "ow_special_1",
		"edges": ["ow_special_2"],
	},
	{
		"stage_id": "special_2_tubular",
		"display_name": "Tubular",
		"biome": "special",
		"file": "res://data/campaign/special/special_2_tubular.json",
		"overworld_node": "ow_special_2",
		"edges": ["ow_special_3"],
	},
	{
		"stage_id": "special_3_way_cool",
		"display_name": "Way Cool",
		"biome": "special",
		"file": "res://data/campaign/special/special_3_way_cool.json",
		"overworld_node": "ow_special_3",
		"edges": ["ow_special_4"],
	},
	{
		"stage_id": "special_4_awesome",
		"display_name": "Awesome",
		"biome": "special",
		"file": "res://data/campaign/special/special_4_awesome.json",
		"overworld_node": "ow_special_4",
		"edges": ["ow_special_5"],
	},
	{
		"stage_id": "special_5_groovy",
		"display_name": "Groovy",
		"biome": "special",
		"file": "res://data/campaign/special/special_5_groovy.json",
		"overworld_node": "ow_special_5",
		"edges": ["ow_special_6"],
	},
	{
		"stage_id": "special_6_mondo",
		"display_name": "Mondo",
		"biome": "special",
		"file": "res://data/campaign/special/special_6_mondo.json",
		"overworld_node": "ow_special_6",
		"edges": ["ow_special_7"],
	},
	{
		"stage_id": "special_7_outrageous",
		"display_name": "Outrageous",
		"biome": "special",
		"file": "res://data/campaign/special/special_7_outrageous.json",
		"overworld_node": "ow_special_7",
		"edges": ["ow_special_8"],
	},
	{
		"stage_id": "special_8_funky",
		"display_name": "Funky",
		"biome": "special",
		"file": "res://data/campaign/special/special_8_funky.json",
		"overworld_node": "ow_special_8",
		"edges": ["ow_w1_1"],
	},
]

## Registry keyed by world number. M61-M68 append new worlds here without
## touching the accessor API below.
const WORLD_REGISTRY: Dictionary = {
	1: WORLD_1_STAGES,
	2: WORLD_2_STAGES,
	3: WORLD_3_STAGES,
	4: WORLD_4_STAGES,
	5: WORLD_5_STAGES,
	6: WORLD_6_STAGES,
	7: WORLD_7_STAGES,
	8: STAR_ROAD_STAGES,
	9: SPECIAL_WORLD_STAGES,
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