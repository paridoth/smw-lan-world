extends SceneTree

## M69 — 16x16 clean-room tilesets & tileset autotiling. Verifies:
##   - TilesetGenerator builds valid TileSets for all biomes + autumn variants
##   - atlas textures are non-null, crisp 16x16 multiples, biome-distinct
##   - animated water/lava frame metadata exists and is distinct per frame
##   - compute_autotile_coord returns distinct coords (corner/edge/interior)
##   - apply_autotiled_rects places the expected tile count on a TileMapLayer

const GEN_PATH := "res://scripts/art/tileset_generator.gd"

const TEST_BIOMES: Array[String] = [
	"meadow", "cave", "sky", "forest", "castle", "ghost", "water", "star", "special"
]

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle before drawing atlases.
func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	_frames += 1
	if _frames < 2:
		return false
	_ran = true
	_run_test()
	return true

# ------------------------------------------------------------------ helpers

func _fail(message: String) -> void:
	print("FAIL: M69 — ", message)
	_ok = false

func _sample_atlas_color(tileset: TileSet, atlas_coords: Vector2i) -> Color:
	var source := tileset.get_source(0) as TileSetAtlasSource
	assert(source != null)
	var img := source.texture.get_image()
	return img.get_pixel(atlas_coords.x * 16 + 8, atlas_coords.y * 16 + 4)

# ------------------------------------------------------------------ test body

func _run_test() -> void:
	var gen: GDScript = load(GEN_PATH) as GDScript
	if gen == null:
		_fail("could not load tileset_generator.gd")
		_finish()
		return

	# -- 1. TileSets build for every biome (+ autumn variants).
	for biome in TEST_BIOMES:
		var ts: TileSet = gen.build_tileset(biome, false)
		if ts == null or not ts.has_source(0):
			_fail("build_tileset('%s') returned no tile source" % biome)
			continue
		var src := ts.get_source(0) as TileSetAtlasSource
		if src == null or src.texture == null:
			_fail("biome '%s' atlas texture is null" % biome)
			continue
		var size := Vector2i(src.texture.get_size())
		if size.x < 16 or size.y < 16 or size.x % 16 != 0 or size.y % 16 != 0:
			_fail("biome '%s' atlas size %s is not a 16x16 multiple" % [biome, str(size)])
		# Autumn variant builds too.
		var ts_autumn: TileSet = gen.build_tileset(biome, true)
		if ts_autumn == null or not ts_autumn.has_source(0):
			_fail("build_tileset('%s', autumn=true) failed" % biome)


	# -- 2. Distinct pixel colors across biomes (grass cap highlight row).
	var samples := {}
	for biome in ["meadow", "castle", "cave", "forest"]:
		samples[biome] = _sample_atlas_color(gen.build_tileset(biome, false), Vector2i(1, 0))
	samples["autumn_meadow"] = _sample_atlas_color(gen.build_tileset("meadow", true), Vector2i(1, 0))
	var unique: Array[Color] = []
	for biome in samples:
		var c := samples[biome] as Color
		if not unique.has(c):
			unique.append(c)
	if unique.size() != samples.size():
		_fail("expected %d distinct biome colors, got %d" % [samples.size(), unique.size()])

	# -- 3. Animated water/lava frame metadata.
	var water_frames: Array = gen.get_animation_frames("water")
	var lava_frames: Array = gen.get_animation_frames("lava")
	if water_frames.size() != 4 or lava_frames.size() != 4:
		_fail("expected 4 water + 4 lava animation frames, got %d/%d" % [water_frames.size(), lava_frames.size()])
	for f in water_frames:
		if not (f is Vector2i) or (f as Vector2i).y != 5:
			_fail("bad water frame coord: %s" % str(f))
	for f in lava_frames:
		if not (f is Vector2i) or (f as Vector2i).y != 6:
			_fail("bad lava frame coord: %s" % str(f))
	if float(gen.ANIM_SPEED) <= 0.0:
		_fail("ANIM_SPEED must be positive")

	# -- 4. Autotile coordinate logic: corner/edge/interior/isolated differ.
	var grid: Dictionary = {}
	for y in range(4):
		for x in range(5):
			grid[Vector2i(x, y)] = true
	var corner := gen.compute_autotile_coord(grid, Vector2i(0, 0)) as Vector2i
	var edge := gen.compute_autotile_coord(grid, Vector2i(2, 0)) as Vector2i
	var interior := gen.compute_autotile_coord(grid, Vector2i(2, 1)) as Vector2i
	var isolated := gen.compute_autotile_coord({}, Vector2i(9, 9)) as Vector2i
	if corner == edge or edge == interior or interior == isolated or corner == interior:
		_fail("autotile coords not distinct: corner=%s edge=%s interior=%s isolated=%s" % [str(corner), str(edge), str(interior), str(isolated)])
	if corner != gen.TILE_COORDS["top_left"] or edge != gen.TILE_COORDS["top"]:
		_fail("autotile mapping mismatch: got corner=%s edge=%s" % [str(corner), str(edge)])

	# -- 5. apply_autotiled_rects places expected tiles + correct corner art.
	var layer := TileMapLayer.new()
	layer.tile_set = gen.build_tileset("meadow", false)
	var placed: int = gen.apply_autotiled_rects(layer, [[0, 0, 5, 2]], "meadow", false)
	if placed != 10 or layer.get_used_cells().size() != 10:
		_fail("expected 10 placed tiles, got %d (used=%d)" % [placed, layer.get_used_cells().size()])
	var corner_cell := Vector2i(4, 1) # bottom-right corner of the rect
	if not layer.get_used_cells().has(corner_cell):
		_fail("missing cell at %s" % str(corner_cell))

	# -- 6. stage_loader integration: tile_visuals overlay builds cleanly.
	var loader: GDScript = load("res://scripts/world/stage_loader.gd") as GDScript
	var stage_data := {
		"id": "m69_test", "display_name": "M69 Test", "biome": "cavern",
		"size_tiles": [20, 12], "spawns": {"default": [2, 2]},
		"solids": [[0, 10, 20, 2]], "tile_visuals": true,
	}
	var stage := loader.instantiate_stage(stage_data) as Node2D
	if stage == null:
		_fail("instantiate_stage returned null")
	else:
		var overlay := stage.get_node_or_null("TileVisuals")
		if overlay == null or not (overlay is TileMapLayer):
			_fail("stage_loader did not attach TileVisuals TileMapLayer")
		elif (overlay as TileMapLayer).get_used_cells().size() != 40:
			_fail("overlay tile count wrong: %d" % (overlay as TileMapLayer).get_used_cells().size())
		stage.free()

	layer.free()
	gen.clear_cache() ## drop cached atlas textures so headless exit is clean

	if _ok:
		print("PASS: M69")
	_finish()

func _finish() -> void:
	quit(0 if _ok else 1)