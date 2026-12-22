extends RefCounted
class_name StageLoader

## M56 — Data-Driven JSON StageData loader.
## One clean, unified StageData Dictionary format shared by the Phase 8
## handcrafted campaign AND the Phase 11 AI-generated stages:
##
## {
##   "id": String, "display_name": String, "world": int, "biome": String,
##   "size_tiles": [w, h], "spawns": {"default": [tx, ty]},
##   "solids": [[tx, ty, tw, th]], "one_ways": [[tx, ty, tw]],
##   "slopes": [[x0_t, x1_t, y0_t, y1_t, base_y_t]],
##   "warps": [{"name","tx","ty","target_area","target_spawn","style","label"}],
##   "blocks": [{"type","tx","ty","meta"}], "coins": [[tx, ty]],
##   "dragon_coins": [[tx, ty]] (max 5),
##   "enemies": [{"type","tx","ty","variant"}],
##   "midpoint": [tx, ty], "goal_post": [tx, ty],
##   "secret_exit": {"key_tx","key_ty","keyhole_tx","keyhole_ty","target_area"},
##   "boss": {"type","tx","ty","archetype"}, "intent_brief": Dictionary
## }

const TILE: int = 16

## M69 tileset generator (loaded by path — avoids global-class cache staleness).
const TILESET_GEN_SCRIPT := "res://scripts/art/tileset_generator.gd"

const VALID_BIOMES: Array[String] = [
	"meadow", "plains", "cavern", "sky", "water", "ghost", "castle", "star", "special"
]

const BLOCK_TYPES: Dictionary = {
	"question": "res://scripts/world/question_block.gd",
	"brick": "res://scripts/world/brick_block.gd",
	"turn": "res://scripts/world/turn_block.gd",
	"invisible": "res://scripts/world/special_block.gd",
	"vine": "res://scripts/world/special_block.gd",
	"switch_palace": "res://scripts/world/switch_palace_block.gd",
	"on_off": "res://scripts/world/on_off_switch.gd",
	"dotted": "res://scripts/world/dotted_block.gd",
}

const ENEMY_SCRIPTS: Dictionary = {
	"test": "res://scripts/world/test_enemy.gd",
	"galoomba": "res://scripts/enemies/galoomba.gd",
	"koopa": "res://scripts/enemies/koopa.gd",
	"rex": "res://scripts/enemies/rex.gd",
	"ghost": "res://scripts/enemies/ghost_enemy.gd",
	"castle": "res://scripts/enemies/castle_enemy.gd",
	"water": "res://scripts/enemies/water_enemy.gd",
	"piranha_plant": "res://scripts/enemies/piranha_plant.gd",
	"muncher": "res://scripts/enemies/muncher.gd",
	"spiny": "res://scripts/enemies/spiny_beetle.gd",
	"lakitu": "res://scripts/enemies/lakitu.gd",
	"swooper": "res://scripts/enemies/swooper.gd",
	"chargin_chuck": "res://scripts/enemies/chargin_chuck.gd",
	"monty_mole": "res://scripts/enemies/monty_mole.gd",
	"bullet_bill": "res://scripts/enemies/bullet_bill.gd",
	"wiggler": "res://scripts/enemies/wiggler.gd",
}

## Biome palette table (sky / ground / dirt / accent) for every StageData biome.
const BIOME_THEMES: Dictionary = {
	"meadow": {"sky": Color("#5c94fc"), "ground": Color("#48a832"), "dirt": Color("#b86828"), "accent": Color("#f8d830")},
	"plains": {"sky": Color("#68b8ff"), "ground": Color("#58c840"), "dirt": Color("#c87830"), "accent": Color("#ffe048")},
	"cavern": {"sky": Color("#181a38"), "ground": Color("#4868a8"), "dirt": Color("#283458"), "accent": Color("#60e8ff")},
	"sky":    {"sky": Color("#88d8ff"), "ground": Color("#f0d878"), "dirt": Color("#d09840"), "accent": Color("#ffffff")},
	"water":  {"sky": Color("#1c4a9c"), "ground": Color("#2c6ca8"), "dirt": Color("#1c3858"), "accent": Color("#7cd8f0")},
	"ghost":  {"sky": Color("#100c20"), "ground": Color("#382848"), "dirt": Color("#201830"), "accent": Color("#9878b8")},
	"castle": {"sky": Color("#181018"), "ground": Color("#585060"), "dirt": Color("#383040"), "accent": Color("#a8a090")},
	"star":   {"sky": Color("#000010"), "ground": Color("#3020a0"), "dirt": Color("#201878"), "accent": Color("#fff8b0")},
	"special":{"sky": Color("#30104c"), "ground": Color("#7828a0"), "dirt": Color("#48186c"), "accent": Color("#f858e8")},
}

# ------------------------------------------------------------------ validation

## Lenient numeric coercion: accepts int or finite float. Returns NaN-safe int.
static func _as_int(value: Variant, fallback: int = 0) -> int:
	if value is int:
		return int(value)
	if value is float and is_finite(float(value)):
		return int(floor(float(value)))
	return fallback

static func _is_int_like(value: Variant) -> bool:
	if value is int:
		return true
	if value is float:
		return is_finite(float(value))
	return false

## Returns an empty Array[String] when `data` is a valid StageData dict,
## otherwise a list of human-readable error strings.
static func validate_stage_data(data: Dictionary) -> Array[String]:
	var errors: Array[String] = []

	if not data.has("id") or str(data["id"]) == "":
		errors.append("missing or empty 'id'")
	if not data.has("display_name") or str(data["display_name"]) == "":
		errors.append("missing or empty 'display_name'")
	if not data.has("biome"):
		errors.append("missing 'biome'")
	elif not (VALID_BIOMES.has(str(data["biome"]))):
		errors.append("unknown biome '" + str(data["biome"]) + "'")

	# size_tiles: [w, h] positive ints -> stage bounds.
	var size_ok := false
	if data.has("size_tiles") and data["size_tiles"] is Array and (data["size_tiles"] as Array).size() >= 2:
		var st: Array = data["size_tiles"]
		var w := _as_int(st[0], -1)
		var h := _as_int(st[1], -1)
		if w > 0 and h > 0:
			size_ok = true
	if not size_ok:
		errors.append("'size_tiles' must be [w, h] with positive tile counts")

	# spawns['default'] must exist as [tx, ty].
	var spawn_ok := false
	if data.has("spawns") and data["spawns"] is Dictionary:
		var sp: Dictionary = data["spawns"]
		if sp.has("default") and sp["default"] is Array and (sp["default"] as Array).size() >= 2:
			var d: Array = sp["default"]
			spawn_ok = _is_int_like(d[0]) and _is_int_like(d[1])
	if not spawn_ok:
		errors.append("missing 'spawns.default' [tx, ty]")

	# Terrain primitives must be well-formed.
	if data.has("solids") and data["solids"] is Array:
		var i := 0
		for entry in data["solids"]:
			if not (entry is Array and (entry as Array).size() >= 4):
				errors.append("solids[%d] must be [tx, ty, tw, th]" % i)
			else:
				var s: Array = entry
				if _as_int(s[2], 0) < 1 or _as_int(s[3], 0) < 1:
					errors.append("solids[%d] has non-positive extent" % i)
			i += 1

	if data.has("one_ways") and data["one_ways"] is Array:
		var j := 0
		for entry in data["one_ways"]:
			if not (entry is Array and (entry as Array).size() >= 3):
				errors.append("one_ways[%d] must be [tx, ty, tw]" % j)
			else:
				var o: Array = entry
				if _as_int(o[2], 0) < 1:
					errors.append("one_ways[%d] has non-positive width" % j)
			j += 1

	if data.has("slopes") and data["slopes"] is Array:
		var k := 0
		for entry in data["slopes"]:
			if not (entry is Array and (entry as Array).size() >= 5):
				errors.append("slopes[%d] must be [x0_t, x1_t, y0_t, y1_t, base_y_t]" % k)
			k += 1

	# Warps need a name + destination.
	if data.has("warps") and data["warps"] is Array:
		var wi := 0
		for entry in data["warps"]:
			if not (entry is Dictionary):
				errors.append("warps[%d] must be a Dictionary" % wi)
			else:
				var w: Dictionary = entry
				if str(w.get("name", "")) == "" or str(w.get("target_area", "")) == "":
					errors.append("warps[%d] missing 'name'/'target_area'" % wi)
			wi += 1

	# Blocks must declare a known type.
	if data.has("blocks") and data["blocks"] is Array:
		var bi := 0
		for entry in data["blocks"]:
			if not (entry is Dictionary) or not BLOCK_TYPES.has(str((entry as Dictionary).get("type", ""))):
				errors.append("blocks[%d] has invalid/missing 'type'" % bi)
			bi += 1

	# Dragon Coins: up to 5 per stage.
	if data.has("dragon_coins") and data["dragon_coins"] is Array:
		if (data["dragon_coins"] as Array).size() > 5:
			errors.append("'dragon_coins' exceeds the 5-per-stage limit")

	# Enemies must declare a known type.
	if data.has("enemies") and data["enemies"] is Array:
		var ei := 0
		for entry in data["enemies"]:
			if not (entry is Dictionary) or not ENEMY_SCRIPTS.has(str((entry as Dictionary).get("type", ""))):
				errors.append("enemies[%d] has invalid/missing 'type'" % ei)
			ei += 1

	return errors

# ------------------------------------------------------------------ JSON I/O

## Reads & parses a StageData JSON file from res:// or user://.
## Returns {} when the file is missing or malformed.
static func load_stage_json(file_path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(file_path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}

## Writes pretty-printed StageData JSON. Returns the Error code from FileAccess.
static func save_stage_json(file_path: String, data: Dictionary) -> Error:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return OK

# ------------------------------------------------------------------ instantiation

## Builds a full playable Node2D stage at `world_offset` from StageData.
static func instantiate_stage(data: Dictionary, world_offset: Vector2 = Vector2.ZERO) -> Node2D:
	var root := Node2D.new()
	root.name = "Stage_" + str(data.get("id", "stage"))
	root.position = world_offset

	var size_arr: Array = data.get("size_tiles", [40, 34])
	var stage_w := float(_as_int(size_arr[0], 40)) * TILE
	var stage_h := float(_as_int(size_arr[1], 34)) * TILE
	var bounds := Rect2(Vector2.ZERO, Vector2(stage_w, stage_h))

	var biome := str(data.get("biome", "meadow"))
	if not BIOME_THEMES.has(biome):
		biome = "meadow"
	var theme: Dictionary = BIOME_THEMES[biome]

	_add_sky_background(root, bounds, theme)

	var terrain := Node2D.new()
	terrain.name = "Terrain"
	root.add_child(terrain)
	for entry in data.get("solids", []):
		var s: Array = entry
		_add_solid(terrain, Rect2(
			float(_as_int(s[0])) * TILE, float(_as_int(s[1])) * TILE,
			float(_as_int(s[2])) * TILE, float(_as_int(s[3])) * TILE
		), theme)

	var one_ways := Node2D.new()
	one_ways.name = "OneWays"
	root.add_child(one_ways)
	for entry in data.get("one_ways", []):
		var o: Array = entry
		_add_oneway(one_ways, Rect2(
			float(_as_int(o[0])) * TILE, float(_as_int(o[1])) * TILE,
			float(_as_int(o[2])) * TILE, float(TILE)
		), theme)

	var slopes := Node2D.new()
	slopes.name = "Slopes"
	root.add_child(slopes)
	for entry in data.get("slopes", []):
		var sl: Array = entry
		_add_slope(slopes,
			float(_as_int(sl[0])) * TILE, float(_as_int(sl[1])) * TILE,
			float(_as_int(sl[2])) * TILE, float(_as_int(sl[3])) * TILE,
			float(_as_int(sl[4])) * TILE, theme)

	_add_boundary_walls(root, bounds)
	_add_pit_hazard(root, bounds)

	var warps := Node2D.new()
	warps.name = "Warps"
	root.add_child(warps)
	for entry in data.get("warps", []):
		var w: Dictionary = entry
		var portal: Area2D = load("res://scripts/world/warp_portal.gd").new()
		portal.setup({
			"name": str(w.get("name", "")),
			"pos": _tile_center(_as_int(w.get("tx", 0)), _as_int(w.get("ty", 0))),
			"target_area": str(w.get("target_area", "")),
			"target_spawn": str(w.get("target_spawn", "default")),
			"style": str(w.get("style", "pipe_down")),
			"label": str(w.get("label", "")),
		})
		warps.add_child(portal)

	var stage_id := str(data.get("id", "stage"))
	var blocks := Node2D.new()
	blocks.name = "Blocks"
	root.add_child(blocks)
	for entry in data.get("blocks", []):
		var b: Dictionary = entry
		var block_name := str(b.get("type", "question")) + "_" \
			+ str(_as_int(b.get("tx", 0))) + "_" + str(_as_int(b.get("ty", 0)))
		var block_node := _make_block(str(b.get("type", "question")), block_name, b.get("meta", {}))
		if block_node != null:
			blocks.add_child(block_node)
			block_node.position = _tile_center(_as_int(b.get("tx", 0)), _as_int(b.get("ty", 0)))

	var coins := Node2D.new()
	coins.name = "Coins"
	root.add_child(coins)
	for entry in data.get("coins", []):
		var c: Array = entry
		var coin: Area2D = load("res://scripts/world/coin_pickup.gd").new()
		coin.set("coin_id", "coin_" + str(coins.get_child_count()))
		coin.position = _tile_center(_as_int(c[0]), _as_int(c[1]))
		coins.add_child(coin)

	var dragon_coins := Node2D.new()
	dragon_coins.name = "DragonCoins"
	root.add_child(dragon_coins)
	var dc_index := 0
	for entry in data.get("dragon_coins", []):
		if dc_index >= 5:
			break
		var d: Array = entry
		var coin_node: Area2D = load("res://scripts/world/dragon_coin.gd").new()
		coin_node.set("stage_id", stage_id)
		coin_node.set("coin_index", dc_index)
		coin_node.position = _tile_center(_as_int(d[0]), _as_int(d[1]))
		dragon_coins.add_child(coin_node)
		dc_index += 1

	if data.get("midpoint") is Array and (data["midpoint"] as Array).size() >= 2:
		var m: Array = data["midpoint"]
		var gate: Area2D = load("res://scripts/world/midpoint_gate.gd").new()
		gate.set("stage_id", stage_id)
		gate.position = _tile_center(_as_int(m[0]), _as_int(m[1]))
		root.add_child(gate)

	if data.get("goal_post") is Array and (data["goal_post"] as Array).size() >= 2:
		var g: Array = data["goal_post"]
		var post: Area2D = load("res://scripts/world/goal_post.gd").new()
		post.set("stage_id", stage_id)
		post.position = _tile_center(_as_int(g[0]), _as_int(g[1]))
		root.add_child(post)

	if data.has("secret_exit") and data["secret_exit"] is Dictionary:
		var se: Dictionary = data["secret_exit"]
		var secret := Node2D.new()
		secret.name = "SecretExit"
		root.add_child(secret)
		var key: CharacterBody2D = load("res://scripts/world/key_item.gd").new()
		key.position = _tile_center(_as_int(se.get("key_tx", 0)), _as_int(se.get("key_ty", 0)))
		secret.add_child(key)
		var hole: Area2D = load("res://scripts/world/keyhole_exit.gd").new()
		hole.set("stage_id", stage_id)
		hole.set("target_area", str(se.get("target_area", "")))
		hole.position = _tile_center(_as_int(se.get("keyhole_tx", 0)), _as_int(se.get("keyhole_ty", 0)))
		secret.add_child(hole)

	var enemies := Node2D.new()
	enemies.name = "Enemies"
	root.add_child(enemies)
	for entry in data.get("enemies", []):
		var e: Dictionary = entry
		var enemy_node := _make_enemy(str(e.get("type", "test")), str(e.get("variant", "")))
		if enemy_node != null:
			enemy_node.position = Vector2(
				float(_as_int(e.get("tx", 0))) * TILE + 8.0,
				float(_as_int(e.get("ty", 0)) + 1) * TILE)
			enemies.add_child(enemy_node)

	# M69 — optional clean-room tileset art overlay (opt-in per StageData via
	# "tile_visuals": true + "autumn"). Off by default so M56-M68 behavior is
	# untouched; when enabled, auto-tiled ground art draws above the flat
	# ColorRect terrain.
	if bool(data.get("tile_visuals", false)):
		_add_tile_art_overlay(root, data, biome)

	root.set_meta("stage_data", data.duplicate(true))
	root.set_meta("spawn_counts", {
		"solids": int(data.get("solids", []).size()),
		"one_ways": int(data.get("one_ways", []).size()),
		"slopes": int(data.get("slopes", []).size()),
		"warps": int(data.get("warps", []).size()),
		"blocks": int(data.get("blocks", []).size()),
		"coins": int(data.get("coins", []).size()),
		"dragon_coins": min(int(data.get("dragon_coins", []).size()), 5),
		"enemies": int(data.get("enemies", []).size()),
	})
	return root

# ------------------------------------------------------------------ factories

static func _make_block(block_type: String, block_name: String, meta: Variant) -> Node:
	if not BLOCK_TYPES.has(block_type):
		return null
	var node: Node = load(BLOCK_TYPES[block_type]).new()
	match block_type:
		"question":
			# block_id doubles as the node name (applied in _ready()).
			node.set("block_id", block_name)
			if meta is Dictionary and (meta as Dictionary).has("reward_type"):
				node.set("reward_type", str((meta as Dictionary)["reward_type"]))
		"brick":
			node.set("block_id", block_name)
		"invisible":
			node.set("block_type", "invisible")
		"vine":
			node.set("block_type", "vine")
	if meta is Dictionary:
		for key in (meta as Dictionary):
			if key in node:
				node.set(str(key), (meta as Dictionary)[key])
	return node

static func _make_enemy(enemy_type: String, variant: String) -> CharacterBody2D:
	if not ENEMY_SCRIPTS.has(enemy_type):
		return null
	var node: CharacterBody2D = load(ENEMY_SCRIPTS[enemy_type]).new()
	if variant != "":
		match enemy_type:
			"ghost", "castle", "water":
				node.set("variant", variant)
			"koopa":
				if variant == "paratroopa":
					node.set("koopa_color", "green")
					node.set("has_wings", true)
				elif variant != "":
					node.set("koopa_color", variant)
			"galoomba":
				node.set("has_parachute", variant == "paragoomba")
	return node

# ------------------------------------------------------------------ helpers

## Maps campaign StageData biome names onto TilesetGenerator palette keys.
static func tileset_biome_for(biome: String) -> String:
	match biome:
		"plains":
			return "forest"
		"cavern":
			return "cave"
	return biome

## Builds a TileMapLayer visual overlay auto-tiled from the stage's solids.
static func _add_tile_art_overlay(root: Node2D, data: Dictionary, biome: String) -> void:
	var layer := TileMapLayer.new()
	layer.name = "TileVisuals"
	var gen: GDScript = load(TILESET_GEN_SCRIPT) as GDScript
	layer.tile_set = gen.build_tileset(tileset_biome_for(biome), bool(data.get("autumn", false)))
	layer.z_index = 5
	root.add_child(layer)
	gen.apply_autotiled_rects(layer, data.get("solids", []), tileset_biome_for(biome), bool(data.get("autumn", false)))

static func _tile_center(tx: int, ty: int) -> Vector2:
	return Vector2(float(tx) * TILE + 8.0, float(ty) * TILE + 8.0)

static func _add_solid(parent: Node, rect: Rect2, theme: Dictionary) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = rect.size
	shape.shape = rect_shape
	shape.position = rect.get_center()
	body.add_child(shape)

	var dirt := ColorRect.new()
	dirt.color = theme["dirt"]
	dirt.position = rect.position
	dirt.size = rect.size
	parent.add_child(dirt)

	if rect.size.y > 4.0:
		var grass := ColorRect.new()
		grass.color = theme["ground"]
		grass.position = Vector2(rect.position.x, rect.position.y)
		grass.size = Vector2(rect.size.x, 4.0)
		parent.add_child(grass)

static func _add_oneway(parent: Node, rect: Rect2, theme: Dictionary) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	parent.add_child(body)

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = rect.size
	shape.shape = rect_shape
	shape.position = rect.get_center()
	shape.one_way_collision = true
	body.add_child(shape)

	var bar := ColorRect.new()
	bar.color = (theme["dirt"] as Color).darkened(0.15)
	bar.position = rect.position
	bar.size = rect.size
	parent.add_child(bar)

	var trim := ColorRect.new()
	trim.color = theme["accent"]
	trim.position = rect.position
	trim.size = Vector2(rect.size.x, 3.0)
	parent.add_child(trim)

static func _add_slope(parent: Node, left_x: float, right_x: float, left_y: float, right_y: float, base_y: float, theme: Dictionary) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)

	var points := PackedVector2Array([
		Vector2(left_x, left_y),
		Vector2(right_x, right_y),
		Vector2(right_x, base_y),
		Vector2(left_x, base_y)
	])
	var poly := CollisionPolygon2D.new()
	poly.polygon = points
	body.add_child(poly)

	var dirt := Polygon2D.new()
	dirt.color = theme["dirt"]
	dirt.polygon = PackedVector2Array(points)
	parent.add_child(dirt)

static func _add_boundary_walls(parent: Node, bounds: Rect2) -> void:
	for x in [float(-TILE), bounds.end.x]:
		var body := StaticBody2D.new()
		body.name = "BoundaryWall"
		body.collision_layer = 1
		body.collision_mask = 0
		parent.add_child(body)
		var shape := CollisionShape2D.new()
		var rect_shape := RectangleShape2D.new()
		rect_shape.size = Vector2(TILE, bounds.size.y + 128.0)
		shape.shape = rect_shape
		shape.position = Vector2(x + TILE * 0.5, bounds.get_center().y)
		body.add_child(shape)

static func _add_pit_hazard(parent: Node, bounds: Rect2) -> void:
	var hazard := Area2D.new()
	hazard.name = "PitHazard"
	hazard.collision_layer = 32
	hazard.collision_mask = 4
	parent.add_child(hazard)
	hazard.add_to_group("hazard_pit")

	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(bounds.size.x + 64.0, 96.0)
	shape.shape = rect_shape
	shape.position = Vector2(bounds.get_center().x, bounds.end.y + 32.0)
	hazard.add_child(shape)

static func _add_sky_background(parent: Node, bounds: Rect2, theme: Dictionary) -> void:
	var sky := ColorRect.new()
	sky.name = "Sky"
	sky.color = theme["sky"]
	sky.position = bounds.position - Vector2(64.0, 128.0)
	sky.size = bounds.size + Vector2(128.0, 256.0)
	sky.z_index = -10
	parent.add_child(sky)