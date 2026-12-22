extends RefCounted
class_name TilesetGenerator

## M69 — 16x16 clean-room procedural SNES-style tilesets.
## Generates a per-biome texture atlas Image + ImageTexture + TileSet with:
##   - 3x3 auto-tile ground set (top-left/top/top-right/mid-left/center/
##     mid-right/bot-left/bot/bot-right) + isolated block
##   - semi-solid platform cap, brick block, wood plank, pipe pieces
##   - 4-frame animated water & lava tiles (frame atlas coords via helpers)
## Zero ROM-derived binaries: every pixel is drawn procedurally here.

const TILE := 16
const ANIM_FRAMES := 4
const ANIM_SPEED := 0.12 ## seconds per animation frame

## Atlas column layout (rows of tile coordinates):
## row0: ground top_left/top/top_right      row1: mid_left/center/mid_right
## row2: ground bot_left/bot/bot_right      row3: isolated/platform/brick/plank
## row4: pipe_top_left/pipe_top_right/pipe_body_left/pipe_body_right
## row5: water frames 0-3                   row6: lava frames 0-3
const TILE_COORDS: Dictionary = {
	"top_left": Vector2i(0, 0), "top": Vector2i(1, 0), "top_right": Vector2i(2, 0),
	"mid_left": Vector2i(0, 1), "center": Vector2i(1, 1), "mid_right": Vector2i(2, 1),
	"bot_left": Vector2i(0, 2), "bot": Vector2i(1, 2), "bot_right": Vector2i(2, 2),
	"isolated": Vector2i(0, 3), "platform": Vector2i(1, 3),
	"brick": Vector2i(2, 3), "plank": Vector2i(3, 3),
	"pipe_top_left": Vector2i(0, 4), "pipe_top_right": Vector2i(1, 4),
	"pipe_body_left": Vector2i(2, 4), "pipe_body_right": Vector2i(3, 4),
}

const ATLAS_COLS := 8
const ATLAS_ROWS := 7

## Static per-biome/per-autumn TileSet cache (build_tileset only draws once).
static var _tileset_cache: Dictionary = {}

## Base biome palettes. Each entry: outline / dirt trio / grass / wood / pipe /
## water / lava + a texture `style` so biomes read as intentionally distinct.
const BIOME_PALETTES: Dictionary = {
	"meadow": {"outline": Color("#1c2410"), "dirt": Color("#a86428"), "dirt_dark": Color("#784418"), "dirt_light": Color("#d09048"), "grass": Color("#48b830"), "grass_hi": Color("#90e858"), "wood": Color("#b87830"), "pipe": Color("#20a020"), "water": Color("#3070d8"), "lava": Color("#e04818"), "style": "speckle"},
	"forest": {"outline": Color("#201808"), "dirt": Color("#785020"), "dirt_dark": Color("#503410"), "dirt_light": Color("#a07038"), "grass": Color("#2c8828"), "grass_hi": Color("#68c040"), "wood": Color("#906028"), "pipe": Color("#388828"), "water": Color("#2c68a8"), "lava": Color("#d04010"), "style": "bark"},
	"cave": {"outline": Color("#101018"), "dirt": Color("#5c6478"), "dirt_dark": Color("#3c4258"), "dirt_light": Color("#8890a8"), "grass": Color("#6070a0"), "grass_hi": Color("#98a8d0"), "wood": Color("#685040"), "pipe": Color("#587890"), "water": Color("#2c58b0"), "lava": Color("#e05010"), "style": "speckle"},
	"sky": {"outline": Color("#3050a0"), "dirt": Color("#e8f0ff"), "dirt_dark": Color("#b0c4e8"), "dirt_light": Color("#ffffff"), "grass": Color("#ffffff"), "grass_hi": Color("#ffffff"), "wood": Color("#d0a860"), "pipe": Color("#78c0f0"), "water": Color("#58a8f0"), "lava": Color("#f0a030"), "style": "cloud"},
	"castle": {"outline": Color("#181418"), "dirt": Color("#686070"), "dirt_dark": Color("#484050"), "dirt_light": Color("#9890a0"), "grass": Color("#787080"), "grass_hi": Color("#b0a8b8"), "wood": Color("#685048"), "pipe": Color("#606878"), "water": Color("#3058a0"), "lava": Color("#f05818"), "style": "brick"},
	"ghost": {"outline": Color("#100818"), "dirt": Color("#4c3860"), "dirt_dark": Color("#302040"), "dirt_light": Color("#705888"), "grass": Color("#8060a0"), "grass_hi": Color("#b090d0"), "wood": Color("#584068"), "pipe": Color("#584878"), "water": Color("#3850a0"), "lava": Color("#c04060"), "style": "speckle"},
	"water": {"outline": Color("#0c2040"), "dirt": Color("#386088"), "dirt_dark": Color("#244058"), "dirt_light": Color("#5c88a8"), "grass": Color("#309878"), "grass_hi": Color("#58c8a0"), "wood": Color("#586848"), "pipe": Color("#3890a8"), "water": Color("#2868c0"), "lava": Color("#d85820"), "style": "speckle"},
	"star": {"outline": Color("#100c30"), "dirt": Color("#4030a8"), "dirt_dark": Color("#2c2078"), "dirt_light": Color("#7060d8"), "grass": Color("#9078f0"), "grass_hi": Color("#c8b8ff"), "wood": Color("#504088"), "pipe": Color("#5040c0"), "water": Color("#4058c8"), "lava": Color("#e06028"), "style": "star"},
	"special": {"outline": Color("#200838"), "dirt": Color("#8030a8"), "dirt_dark": Color("#581c78"), "dirt_light": Color("#b060d8"), "grass": Color("#f058c0"), "grass_hi": Color("#ffa0e0"), "wood": Color("#702890"), "pipe": Color("#a038c0"), "water": Color("#4868c8"), "lava": Color("#e84818"), "style": "speckle"},
}

## Autumn overrides applied on top of any biome palette (warm leafy shift).
const AUTUMN_OVERRIDES: Dictionary = {
	"outline": Color("#2a1808"), "dirt": Color("#9c6830"), "dirt_dark": Color("#6c4218"),
	"dirt_light": Color("#cc9448"), "grass": Color("#d07818"), "grass_hi": Color("#f0b040"),
	"wood": Color("#a06828"), "pipe": Color("#908020"), "water": Color("#3868b0"),
	"lava": Color("#e85018"), "style": "speckle",
}

## ------------------------------------------------------------------ caching

## Builds (and caches) the full TileSet for `biome`. Unknown biomes fall back
## to meadow. `autumn` warms every palette with the autumn overrides.
static func build_tileset(biome: String, autumn: bool = false) -> TileSet:
	var key := biome + ("_autumn" if autumn else "")
	if _tileset_cache.has(key):
		return (_tileset_cache[key] as TileSet).duplicate(true)

	var pal := _resolve_palette(biome, autumn)
	var atlas_img := _draw_atlas(pal)
	var tex := ImageTexture.create_from_image(atlas_img)

	var source := TileSetAtlasSource.new()
	source.texture = tex
	source.texture_region_size = Vector2i(TILE, TILE)

	# Register every named tile so TileMapLayer can place them by atlas coord.
	for role in TILE_COORDS:
		source.create_tile(TILE_COORDS[role])
	for i in range(ANIM_FRAMES):
		source.create_tile(_water_frame_coord(i))
		source.create_tile(_lava_frame_coord(i))

	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_SQUARE
	ts.add_source(source, 0)
	_tileset_cache[key] = ts
	return ts.duplicate(true) ## fresh copy per caller; cache stores the template

## Returns the cached Template-free lookup: frame atlas coords for a named
## animation ("water" or "lava"). Empty Array when the name is unknown.
static func get_animation_frames(kind: String) -> Array[Vector2i]:
	var frames: Array[Vector2i] = []
	match kind:
		"water":
			for i in range(ANIM_FRAMES):
				frames.append(_water_frame_coord(i))
		"lava":
			for i in range(ANIM_FRAMES):
				frames.append(_lava_frame_coord(i))
	return frames

## Drops all cached TileSet templates (useful in headless tests / shutdown).
static func clear_cache() -> void:
	_tileset_cache.clear()

## Animated water occupies row 5, lava row 6 of the atlas.
static func _water_frame_coord(frame: int) -> Vector2i:
	return Vector2i(frame % ANIM_FRAMES, 5)

static func _lava_frame_coord(frame: int) -> Vector2i:
	return Vector2i(frame % ANIM_FRAMES, 6)

# ------------------------------------------------------------------ palettes

static func _resolve_palette(biome: String, autumn: bool) -> Dictionary:
	var base: Dictionary = BIOME_PALETTES.get(biome, BIOME_PALETTES["meadow"]).duplicate()
	if autumn:
		for key in AUTUMN_OVERRIDES:
			base[key] = AUTUMN_OVERRIDES[key]
	return base

## Deterministic per-pixel pseudo-random in [0, 1) — keeps textures stable.
static func _hash2(x: int, y: int, salt: int) -> float:
	var h := (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	h = h & 0x7fffffff
	return float(h % 1000) / 1000.0

# ------------------------------------------------------------------ atlas draw

static func _draw_atlas(pal: Dictionary) -> Image:
	var img := Image.create(ATLAS_COLS * TILE, ATLAS_ROWS * TILE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Ground auto-tile set: exposed sides follow each variant's role.
	# Row = [name, expose_top, expose_bottom, expose_left, expose_right].
	var ground_roles: Array = [
		["top_left", true, false, true, false], ["top", true, false, false, false], ["top_right", true, false, false, true],
		["mid_left", false, false, true, false], ["center", false, false, false, false], ["mid_right", false, false, false, true],
		["bot_left", false, true, true, false], ["bot", false, true, false, false], ["bot_right", false, true, false, true],
	]
	for entry in ground_roles:
		var coords := TILE_COORDS[entry[0]] as Vector2i
		_draw_ground_variant(img, coords, pal, bool(entry[1]), bool(entry[2]), bool(entry[3]), bool(entry[4]))

	_draw_isolated_block(img, TILE_COORDS["isolated"], pal)
	_draw_platform_cap(img, TILE_COORDS["platform"], pal)
	_draw_brick(img, TILE_COORDS["brick"], pal)
	_draw_plank(img, TILE_COORDS["plank"], pal)
	_draw_pipe_pieces(img, pal)
	for i in range(ANIM_FRAMES):
		_draw_water_frame(img, _water_frame_coord(i), pal, i)
		_draw_lava_frame(img, _lava_frame_coord(i), pal, i)
	return img

## Ground block: dirt body (style-textured) + grass cap and edge outlines on
## whichever sides face open air.
static func _draw_ground_variant(img: Image, coords: Vector2i, pal: Dictionary, expose_top: bool, expose_bottom: bool, expose_left: bool = false, expose_right: bool = false) -> void:
	var ox := coords.x * TILE
	var oy := coords.y * TILE
	var dirt := pal["dirt"] as Color
	var style := str(pal["style"])

	for y in range(TILE):
		for x in range(TILE):
			var c: Color = dirt
			match style:
				"speckle":
					if _hash2(x, y, 11) < 0.13:
						c = dirt.darkened(0.28)
					elif _hash2(x, y, 29) > 0.92:
						c = dirt.lightened(0.18)
				"brick":
					var row := int(y / 8.0)
					if y % 8 == 7 or (x + (8 if row % 2 == 1 else 0)) % 16 == 15:
						c = dirt.darkened(0.42)
				"bark":
					if x % 5 == 0 and _hash2(x, y, 7) < 0.7:
						c = dirt.darkened(0.3)
				"cloud":
					c = dirt.lightened(0.08) if _hash2(x, y, 5) > 0.4 else dirt.darkened(0.12)
				"star":
					if _hash2(x, y, 3) > 0.9:
						c = (pal["grass"] as Color).lightened(0.4)
			img.set_pixel(ox + x, oy + y, c)

	# Grass cap for top-exposed variants: highlight lip + grass band.
	if expose_top:
		var grass := pal["grass"] as Color
		for x in range(TILE):
			img.set_pixel(ox + x, oy, (pal["grass_hi"] as Color))
			for y in range(1, 4):
				img.set_pixel(ox + x, oy + y, grass)

	# 1px outline + inner shadow on each exposed side.
	var outline := pal["outline"] as Color
	if expose_bottom:
		for x in range(TILE):
			img.set_pixel(ox + x, oy + TILE - 2, dirt.darkened(0.35))
			img.set_pixel(ox + x, oy + TILE - 1, outline)
	if expose_left:
		for y in range(TILE if not expose_top else TILE):
			if expose_top and y < 4:
				continue
			img.set_pixel(ox, oy + y, dirt.darkened(0.35))
			img.set_pixel(ox + 1, oy + y, outline.lightened(0.4).lerp(dirt, 0.5))
	if expose_right:
		for y in range(TILE):
			img.set_pixel(ox + TILE - 2, oy + y, dirt.darkened(0.35))
			img.set_pixel(ox + TILE - 1, oy + y, outline)

	# Bottom-exposed interior highlight row for a rounded look.
	if expose_top and not expose_bottom:
		for x in range(TILE):
			img.set_pixel(ox + x, oy + 4, (pal["grass"] as Color).darkened(0.25))

static func _draw_isolated_block(img: Image, coords: Vector2i, pal: Dictionary) -> void:
	var ox := coords.x * TILE
	var oy := coords.y * TILE
	# Grass-capped body bordered by outlines on all sides so it reads standalone.
	_draw_ground_variant(img, coords, pal, true, true, true, true)
	var outline := pal["outline"] as Color
	for i in range(TILE):
		if i > 0 and i < TILE - 1:
			img.set_pixel(ox + i, oy + TILE - 1, outline)
			if i > 3 and i < TILE - 4:
				img.set_pixel(ox, oy + i, outline)
				img.set_pixel(ox + TILE - 1, oy + i, outline)

static func _draw_platform_cap(img: Image, coords: Vector2i, pal: Dictionary) -> void:
	var ox := coords.x * TILE
	var oy := coords.y * TILE
	var wood := pal["wood"] as Color
	for y in range(TILE):
		for x in range(TILE):
			var c: Color = wood.darkened(0.5) if y > 7 else wood
			if y == 1:
				c = wood.lightened(0.35)
			elif y == 0:
				c = wood.lightened(0.15)
			img.set_pixel(ox + x, oy + y, c)
	# Support pegs under the cap.
	for px in [2, 8, 14]:
		img.set_pixel(ox + px, oy + 9, pal["outline"])

static func _draw_brick(img: Image, coords: Vector2i, pal: Dictionary) -> void:
	var ox := coords.x * TILE
	var oy := coords.y * TILE
	var brick_color := pal["dirt_light"] as Color
	for y in range(TILE):
		for x in range(TILE):
			var row := int(y / 8.0)
			var offset := 4 if row % 2 == 1 else 0
			if y % 8 == 7 or (x + offset) % 8 == 7:
				img.set_pixel(ox + x, oy + y, brick_color.darkened(0.45))
			elif y % 8 == 0 or (x + offset) % 8 == 0:
				img.set_pixel(ox + x, oy + y, brick_color.lightened(0.2))
			else:
				img.set_pixel(ox + x, oy + y, brick_color)

static func _draw_plank(img: Image, coords: Vector2i, pal: Dictionary) -> void:
	var ox := coords.x * TILE
	var oy := coords.y * TILE
	var wood := pal["wood"] as Color
	for y in range(TILE):
		for x in range(TILE):
			var c: Color = wood
			if y % 8 == 7:
				c = wood.darkened(0.5)
			elif y % 8 == 0:
				c = wood.lightened(0.25)
			img.set_pixel(ox + x, oy + y, c)
	# Nail heads for a handcrafted look.
	for nail in [[3, 3], [12, 3], [3, 11], [12, 11]]:
		var p: Array = nail
		img.set_pixel(ox + int(p[0]), oy + int(p[1]), pal["outline"])

static func _draw_pipe_pieces(img: Image, pal: Dictionary) -> void:
	var pipe := pal["pipe"] as Color
	# Pipe rim tiles (top row): wider lip with highlight band.
	var tl := TILE_COORDS["pipe_top_left"] as Vector2i
	var tr := TILE_COORDS["pipe_top_right"] as Vector2i
	for tile in [tl, tr]:
		var pos: Vector2i = tile
		var ox := pos.x * TILE
		var oy := pos.y * TILE
		for y in range(TILE):
			for x in range(TILE):
				var c: Color = pipe
				if y < 4: # rim
					c = pipe.lightened(0.25) if (x == 1 or x == TILE - 2) else pipe
				if y < 4 and y == 1:
					c = pipe.lightened(0.45)
				elif x <= 3 and pos == tl and y >= 4:
					c = pipe.lightened(0.3) # body highlight column
				img.set_pixel(ox + x, oy + y, c)
		# Dark outer edge.
		for y in range(TILE):
			if pos == tl:
				img.set_pixel(ox, oy + y, pipe.darkened(0.5))
			else:
				img.set_pixel(ox + TILE - 1, oy + y, pipe.darkened(0.5))
	# Pipe body tiles (no rim).
	for tile in [TILE_COORDS["pipe_body_left"], TILE_COORDS["pipe_body_right"]]:
		var pos2: Vector2i = tile as Vector2i
		var ox2 := pos2.x * TILE
		var oy2 := pos2.y * TILE
		for y in range(TILE):
			for x in range(TILE):
				var c2: Color = pipe
				if pos2 == TILE_COORDS["pipe_body_left"] and x <= 3:
					c2 = pipe.lightened(0.3)
				img.set_pixel(ox2 + x, oy2 + y, c2)
		for y in range(TILE):
			if pos2 == TILE_COORDS["pipe_body_left"]:
				img.set_pixel(ox2, oy2 + y, pipe.darkened(0.5))
			else:
				img.set_pixel(ox2 + TILE - 1, oy2 + y, pipe.darkened(0.5))

## Animated water surface: sine wave crests that travel with the frame index.
static func _draw_water_frame(img: Image, coords: Vector2i, pal: Dictionary, frame: int) -> void:
	var ox := coords.x * TILE
	var oy := coords.y * TILE
	var base := (pal["water"] as Color)
	for y in range(TILE):
		for x in range(TILE):
			var c: Color = base.darkened(0.35 * float(y) / 15.0)
			if y == 1 or y == 2:
				c = base.lightened(0.45) if y == 1 else base.lightened(0.2)
			var wave := int(sin(TAU * float(x) / 16.0 + TAU * float(frame) / 4.0) * 2.0)
			if y == 5 + wave or y == 11 - wave:
				c = base.lightened(0.35)
			img.set_pixel(ox + x, oy + y, c)

## Animated lava: bright bubbles rise/shift horizontally each frame.
static func _draw_lava_frame(img: Image, coords: Vector2i, pal: Dictionary, frame: int) -> void:
	var ox := coords.x * TILE
	var oy := coords.y * TILE
	var base := (pal["lava"] as Color)
	for y in range(TILE):
		for x in range(TILE):
			var c: Color = base.darkened(0.3) if y < 4 else base.lightened(-0.15)
			if y == 2:
				c = base.lightened(0.4) # molten surface glint
			var bubble_x := (x - frame * 3 + 16) % 16
			var bubble_y := (y + frame * 4) % 16
			if bubble_x >= 5 and bubble_x <= 8 and bubble_y >= 9 and bubble_y <= 12:
				c = base.lightened(0.3) if _hash2(bubble_x, bubble_y, 17) < 0.5 else c
			img.set_pixel(ox + x, oy + y, c)

# ------------------------------------------------------------------ autotiling

## Inspects N/S/E/W occupancy of `grid` (Dictionary<Vector2i -> bool>) and
## returns the atlas tile coordinate of the matching 3x3 auto-tile ground piece.
static func compute_autotile_coord(grid: Dictionary, cell: Vector2i) -> Vector2i:
	var solid_up := grid.has(cell + Vector2i(0, -1)) and bool(grid[cell + Vector2i(0, -1)])
	var solid_down := grid.has(cell + Vector2i(0, 1)) and bool(grid[cell + Vector2i(0, 1)])
	var solid_left := grid.has(cell + Vector2i(-1, 0)) and bool(grid[cell + Vector2i(-1, 0)])
	var solid_right := grid.has(cell + Vector2i(1, 0)) and bool(grid[cell + Vector2i(1, 0)])

	var open_up := not solid_up
	var open_down := not solid_down
	var open_left := not solid_left
	var open_right := not solid_right

	if not (open_up or open_down or open_left or open_right):
		return TILE_COORDS["center"]
	if open_up and open_down and open_left and open_right:
		return TILE_COORDS["isolated"]

	var key := ""
	if open_up:
		key += "T"
	if open_down:
		key += "B"
	if open_left:
		key += "L"
	if open_right:
		key += "R"

	match key:
		"T":
			return TILE_COORDS["top"]
		"B":
			return TILE_COORDS["bot"]
		"L":
			return TILE_COORDS["mid_left"]
		"R":
			return TILE_COORDS["mid_right"]
		"TL":
			return TILE_COORDS["top_left"]
		"TR":
			return TILE_COORDS["top_right"]
		"BL":
			return TILE_COORDS["bot_left"]
		"BR":
			return TILE_COORDS["bot_right"]
		"LR":
			return TILE_COORDS["mid_left"] ## vertical column segment edge
	return TILE_COORDS["center"]

## Populates `layer` with auto-tiled ground for every [tx, ty, tw, th] rect in
## `rects` (tile-space). Neighbor occupancy is computed from ALL rects first so
## shared borders tile seamlessly. Returns the number of tiles placed.
static func apply_autotiled_rects(layer: TileMapLayer, rects: Array, biome: String, autumn: bool = false) -> int:
	if layer == null or layer.tile_set == null:
		layer.tile_set = build_tileset(biome, autumn)

	# Pass 1 — occupancy grid of every solid cell.
	var grid: Dictionary = {}
	for entry in rects:
		var r: Array = entry
		if r.size() < 4:
			continue
		var w := int(r[2])
		var h := int(r[3])
		for y in range(h):
			for x in range(w):
				grid[Vector2i(int(r[0]) + x, int(r[1]) + y)] = true

	# Pass 2 — pick per-cell auto-tile piece and place it.
	var placed := 0
	for cell in grid:
		var coords: Vector2i = cell as Vector2i
		layer.set_cell(coords, 0, compute_autotile_coord(grid, coords))
		placed += 1
	return placed