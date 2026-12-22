extends Node

const GRID_COLUMNS: int = 16
const SLOT_SPACING: float = 32768.0
const TILE_SIZE: int = 16

var AREAS = {
    "hub_meadow": {
        "slot_id": 0,
        "display_name": "Yoshi Hub",
        "bounds": Rect2(0, 0, 1440, 544),
        "theme": { "sky": Color("#5c94fc"), "ground": Color("#48a832"), "dirt": Color("#b86828"), "accent": Color("#f8d830") },
        "spawn_points": { "default": Vector2(160, 448), "from_plains": Vector2(1280, 448), "from_cavern": Vector2(640, 448), "from_sky": Vector2(960, 288) }
    },
    "sunlit_plains": {
        "slot_id": 1,
        "display_name": "Sunlit Plains",
        "bounds": Rect2(0, 0, 1920, 544),
        "theme": { "sky": Color("#68b8ff"), "ground": Color("#58c840"), "dirt": Color("#c87830"), "accent": Color("#ffe048") },
        "spawn_points": { "default": Vector2(128, 448), "from_hub": Vector2(128, 448), "from_cavern": Vector2(1760, 448) }
    },
    "crystal_cavern": {
        "slot_id": 2,
        "display_name": "Crystal Cavern",
        "bounds": Rect2(0, 0, 1600, 544),
        "theme": { "sky": Color("#181a38"), "ground": Color("#4868a8"), "dirt": Color("#283458"), "accent": Color("#60e8ff") },
        "spawn_points": { "default": Vector2(128, 448), "from_hub": Vector2(128, 448), "from_plains": Vector2(1440, 448), "from_sky": Vector2(800, 224) }
    },
    "sky_bridges": {
        "slot_id": 3,
        "display_name": "Sky Bridges",
        "bounds": Rect2(0, 0, 1760, 608),
        "theme": { "sky": Color("#88d8ff"), "ground": Color("#f0d878"), "dirt": Color("#d09840"), "accent": Color("#ffffff") },
        "spawn_points": { "default": Vector2(128, 480), "from_hub": Vector2(128, 480), "from_cavern": Vector2(1600, 480) }
    }
}

func has_area(area_id: String) -> bool:
    return AREAS.has(area_id)

func get_area(area_id: String) -> Dictionary:
    return AREAS[area_id]

func get_all_area_ids() -> Array[String]:
    var ids: Array[String] = []
    for area_id in AREAS:
        ids.append(area_id)
    return ids

func get_world_offset(area_id: String) -> Vector2:
    var slot_id: int = get_area(area_id)["slot_id"]
    return Vector2(
        float(slot_id % GRID_COLUMNS) * SLOT_SPACING,
        float(int(float(slot_id) / GRID_COLUMNS)) * SLOT_SPACING
    )

func get_world_spawn(area_id: String, spawn_name: String = "default") -> Vector2:
    var local_spawn: Vector2 = get_area(area_id)["spawn_points"][spawn_name]
    return get_world_offset(area_id) + local_spawn

func get_world_bounds(area_id: String) -> Rect2:
    var local_bounds: Rect2 = get_area(area_id)["bounds"]
    return Rect2(get_world_offset(area_id) + local_bounds.position, local_bounds.size)

func get_area_at_world_pos(world_pos: Vector2) -> String:
    for area_id in get_all_area_ids():
        var bounds: Rect2 = get_world_bounds(area_id)
        if bounds.has_point(world_pos):
            return area_id
    return ""
