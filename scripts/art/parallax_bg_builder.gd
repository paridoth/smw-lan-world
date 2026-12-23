extends RefCounted
class_name ParallaxBgBuilder

## M70 — Clean-room 16-bit SNES-style multi-layer parallax backdrops.
## Builds a container Node2D ('ParallaxBackdrop') with 3 Parallax2D layers
## (Far/Mid/Near), each holding a Sprite2D with a procedurally drawn
## 256x144 seamless ImageTexture tailored per biome. Zero ROM-derived data:
## every pixel is generated here from gradients, sine hills, and hash noise.

const TEX_W := 256
const TEX_H := 144

const LAYER_NAMES: Array[String] = ["FarLayer", "MidLayer", "NearLayer"]

static func get_layer_scroll_scales() -> Array[Vector2]:
	var scales: Array[Vector2] = []
	scales.append(Vector2(0.08, 0.02)) ## far sky/backdrop
	scales.append(Vector2(0.25, 0.08)) ## distant silhouettes
	scales.append(Vector2(0.55, 0.15)) ## near hills / clouds / foliage
	return scales

static func get_supported_biomes() -> Array[String]:
	var biomes: Array[String] = []
	for b in ["meadow", "cave", "sky", "forest", "castle", "ghost", "water", "star", "special"]:
		biomes.append(b)
	return biomes

## Builds the full parallax backdrop. The returned node owns 3 Parallax2D
## children and carries 'biome' / 'autumn' metadata for callers.
static func build_parallax(biome: String, autumn: bool = false) -> Node2D:
	var container := Node2D.new()
	container.name = "ParallaxBackdrop"
	container.set_meta("biome", biome)
	container.set_meta("autumn", autumn)

	var scales := get_layer_scroll_scales()
	for i in range(3):
		var layer := Parallax2D.new()
		layer.name = LAYER_NAMES[i]
		layer.scroll_scale = scales[i]
		layer.repeat_size = Vector2(640, 0) ## seamless horizontal repeat at 2.5x scale (256 * 2.5)
		var spr := Sprite2D.new()
		spr.name = "LayerSprite"
		spr.centered = false
		spr.scale = Vector2(2.5, 2.5) ## 256x144 texture -> 640x360 viewport
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.texture = ImageTexture.create_from_image(_layer_image(biome, autumn, i))
		layer.add_child(spr)
		container.add_child(layer)
	return container

# ------------------------------------------------------------------ helpers

static func _hash01(seed: int, n: int) -> float:
	var v := sin(float(n) * 12.9898 + float(seed) * 78.233) * 43758.5453
	return fmod(absf(v), 1.0)

static func _biome_seed(biome: String, autumn: bool) -> int:
	var s := 0
	for c in biome.to_utf8_buffer():
		s = (s * 31 + int(c)) & 0x7fffffff
	if autumn:
		s ^= 0x5eed
	return s

## Warm amber shift applied on top of any biome palette when autumn == true.
static func _autumn_shift(c: Color, autumn: bool) -> Color:
	if not autumn:
		return c
	var r := clampf(c.r * 1.25 + 0.08, 0.0, 1.0)
	var g := clampf(c.g * 1.05, 0.0, 1.0)
	var b := clampf(c.b * 0.55, 0.0, 1.0)
	return Color(r, g, b, c.a)

static func _fill_vgrad(img: Image, top: Color, bot: Color) -> void:
	for y in range(TEX_H):
		var t := float(y) / float(TEX_H - 1)
		var row := top.lerp(bot, t)
		for x in range(TEX_W):
			img.set_pixel(x, y, row)

static func _px_wrap(img: Image, x: int, y: int, c: Color) -> void:
	if c.a <= 0.0:
		return
	var wx := (x % TEX_W + TEX_W) % TEX_W
	if y >= 0 and y < TEX_H:
		img.set_pixel(wx, y, c)

static func _disc(img: Image, cx: int, cy: int, r: int, c: Color) -> void:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy <= r * r:
				_px_wrap(img, cx + dx, cy + dy, c)

static func _hill_fill(img: Image, base_y: float, amp: float, period: float, phase: float, col: Color) -> void:
	for x in range(TEX_W):
		var y := base_y + amp * sin(TAU * float(x) / period + phase)
		for yy in range(int(y), TEX_H):
			img.set_pixel(x, yy, col)

## Periodic sine ridge with dithered top edge — classic SNES backdrop look.
static func _ridge(img: Image, base_y: float, amp: float, period: float, phase: float,
		col: Color, hi: Color) -> void:
	for x in range(TEX_W):
		var y := int(base_y + amp * sin(TAU * float(x) / period + phase))
		_px_wrap(img, x, y, hi)
		_px_wrap(img, x, y + 1, col)
		for yy in range(y + 2, TEX_H):
			img.set_pixel(x, yy, col)

static func _cloud_puff(img: Image, cx: int, cy: int, w: int, body: Color, shade: Color) -> void:
	_disc(img, cx, cy, w / 3, body)
	_disc(img, cx - w / 3, cy + w / 8, w / 4, body)
	_disc(img, cx + w / 3, cy + w / 10, w / 4, body)
	for dy in range(w / 5):
		for dx in range(-w / 2, w / 2):
			_px_wrap(img, cx + dx, cy + w / 3 - dy / 2, shade)

# -------------------------------------------------------------- layer art

static func _layer_image(biome: String, autumn: bool, layer: int) -> Image:
	var img := Image.create(TEX_W, TEX_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0)) ## start fully transparent so unused areas stay clear
	match biome:
		"meadow": _art_meadow(img, autumn, layer)
		"cave": _art_cave(img, autumn, layer)
		"sky": _art_sky(img, autumn, layer)
		"forest": _art_forest(img, autumn, layer)
		"castle": _art_castle(img, autumn, layer)
		"ghost": _art_ghost(img, autumn, layer)
		"water": _art_water(img, autumn, layer)
		"star": _art_star(img, autumn, layer)
		"special": _art_special(img, autumn, layer)
	return img

static func _art_meadow(img: Image, autumn: bool, layer: int) -> void:
	match layer:
		0: ## bright sky + drifting clouds
			_fill_vgrad(img, Color("#68a8f8"), Color("#b8e0f8"))
			for i in range(5):
				var cx := int(_hash01(i, 1) * TEX_W)
				_cloud_puff(img, cx, 14 + int(_hash01(i, 2) * 30), 44, Color("#ffffff"), Color("#d8ecf8"))
		1: ## distant rolling hills (periodic => seamless)
			var far := _autumn_shift(Color("#78b850"), autumn)
			var far_hi := _autumn_shift(Color("#a0d870"), autumn)
			_ridge(img, 92.0, 14.0, 128.0, 0.8, far, far_hi)
		2: ## near hills + bushes
			var grass := _autumn_shift(Color("#3c9828"), autumn)
			var grass_hi := _autumn_shift(Color("#68c040"), autumn)
			_ridge(img, 118.0, 12.0, 256.0, 2.4, grass, grass_hi)
			for i in range(4):
				var bx := int(_hash01(i, 7) * TEX_W)
				_disc(img, bx, 138, 10 + int(_hash01(i, 8) * 6), grass)

static func _art_cave(img: Image, autumn: bool, layer: int) -> void:
	match layer:
		0: ## deep dark rock gradient + faint glow seams
			_fill_vgrad(img, Color("#0c0e18"), Color("#282c44"))
			for i in range(6):
				var x0 := int(_hash01(i, 3) * TEX_W)
				for y in range(144):
					_px_wrap(img, x0 + int(3.0 * sin(y * 0.2 + float(i))), y, Color("#383e5c"))
		1: ## stalactites hanging from the ceiling
			var rock := _autumn_shift(Color("#4a5068"), autumn)
			_fill_vgrad(img, Color(0, 0, 0, 0), Color(0, 0, 0, 0))
			for i in range(7):
				var x0 := int(_hash01(i, 11) * TEX_W)
				var len := 24 + int(_hash01(i, 12) * 30)
				for dx in range(-8, 9):
					var h := int(len * (1.0 - absf(float(dx)) / 9.0))
					for dy in range(h):
						_px_wrap(img, x0 + dx, dy, rock if absf(float(dx)) > 2.0 else Color("#5c6478"))
		2: ## cavern floor arches / mounds
			var rock := _autumn_shift(Color("#3c4258"), autumn)
			var rim := _autumn_shift(Color("#586080"), autumn)
			_ridge(img, 128.0, 8.0, 64.0, 0.0, rock, rim)
			for i in range(3):
				var ax := int(_hash01(i, 15) * TEX_W)
				for dy in range(28):
					for dx in range(-20, 21):
						if dx * dx / 400.0 + float(dy) * float(dy) / 784.0 <= 1.0:
							_px_wrap(img, ax + dx, 143 - dy, rock if absf(float(dx)) > 14 else rim)

static func _art_sky(img: Image, autumn: bool, layer: int) -> void:
	match layer:
		0: ## high thin cloud band
			_fill_vgrad(img, Color("#4890e8"), Color("#90c8f8"))
			for x in range(TEX_W):
				if int(2.0 * sin(TAU * float(x) / 64.0)) == 0:
					_px_wrap(img, x, 20 + int(3.0 * sin(float(x) * 0.1)), Color("#ffffff", 0.7))
		1: ## distant cumulus line
			for i in range(6):
				var cx := int(_hash01(i, 21) * TEX_W)
				_cloud_puff(img, cx, 60 + int(_hash01(i, 22) * 14), 34, Color("#ffffff"), Color("#dcecf8"))
		2: ## big foreground cumulus
			for i in range(4):
				var cx := int(_hash01(i, 25) * TEX_W)
				_cloud_puff(img, cx, 116 + int(_hash01(i, 26) * 8), 72, Color("#ffffff"), Color("#c8dcf0"))

static func _art_forest(img: Image, autumn: bool, layer: int) -> void:
	match layer:
		0: ## dim green canopy wash
			_fill_vgrad(img, Color("#1c3818"), Color("#385828"))
		1: ## distant canopy silhouette
			var leaf := _autumn_shift(Color("#244c1c"), autumn)
			for x in range(TEX_W):
				var y := 66.0 + 10.0 * sin(TAU * float(x) / 86.0) + 5.0 * sin(TAU * float(x) / 32.0 + 1.2)
				for yy in range(int(y), TEX_H):
					img.set_pixel(x, yy, leaf if (x + yy) % 7 != 0 else Color("#183414"))
		2: ## near tree trunks + hanging leaves
			var trunk := _autumn_shift(Color("#4c3418"), autumn)
			var leaf := _autumn_shift(Color("#2c5820"), autumn)
			for i in range(4):
				var tx := int(_hash01(i, 31) * TEX_W)
				for y in range(60 + int(_hash01(i, 32) * 20), TEX_H):
					_px_wrap(img, tx, y, trunk)
					_px_wrap(img, tx + 1, y, trunk.darkened(0.3))
				_disc(img, tx, 64 + int(_hash01(i, 33) * 12), 16, leaf)

static func _art_castle(img: Image, autumn: bool, layer: int) -> void:
	match layer:
		0: ## dark ominous sky with faint window glow dots
			_fill_vgrad(img, Color("#181420"), Color("#382c40"))
			for i in range(5):
				var wx := 20 + int(_hash01(i, 41) * (TEX_W - 40))
				var wy := 24 + int(_hash01(i, 42) * 40)
				_disc(img, wx, wy, 3, Color("#f0a030", 0.8))
		1: ## stone battlements (crenellation pattern, wraps at 256)
			var stone := _autumn_shift(Color("#4c4656"), autumn)
			for x in range(TEX_W):
				var block := (x / 32) % 2 == 0
				var top := 74 if block else 86
				for yy in range(top, TEX_H):
					var mortar := (yy - top) % 12 == 0 or (x + (int((yy - top) / 12) % 2) * 16) % 32 == 0
					img.set_pixel(x, yy, Color("#38323e") if mortar else stone)
		2: ## near battlements + lava glow strip at the base
			var stone := _autumn_shift(Color("#5c5468"), autumn)
			for x in range(TEX_W):
				var block := (x / 40) % 2 == 0
				var top := 100 if block else 114
				for yy in range(top, TEX_H - 10):
					img.set_pixel(x, yy, stone if (x + yy) % 9 != 0 else stone.darkened(0.25))
			for x in range(TEX_W):
				var glow := Color("#f05818").lerp(Color("#f8b030"), 0.5 + 0.5 * sin(TAU * float(x) / 64.0))
				for yy in range(TEX_H - 10, TEX_H):
					img.set_pixel(x, yy, glow)

static func _art_ghost(img: Image, autumn: bool, layer: int) -> void:
	match layer:
		0: ## sickly purple night + haunted moon
			_fill_vgrad(img, Color("#140c24"), Color("#302048"))
			_disc(img, 64, 34, 18, Color("#d8d0a0"))
			_disc(img, 58, 30, 16, Color("#1c1430")) ## crescent bite
			for i in range(10):
				var gx := int(_hash01(i, 51) * TEX_W)
				_px_wrap(img, gx, int(_hash01(i, 52) * 60), Color("#b0a0d8", 0.35))
		1: ## distant graveyard fence silhouettes + haunted windows
			var wall := _autumn_shift(Color("#241838"), autumn)
			for i in range(4):
				var hx := int(_hash01(i, 55) * TEX_W)
				for yy in range(70, TEX_H):
					_px_wrap(img, hx, yy, wall)
				_disc(img, hx, 70, 6, wall)
			for i in range(3):
				var wx := 40 + int(_hash01(i, 56) * (TEX_W - 80))
				_disc(img, wx, 96, 2, Color("#c8b0f0", 0.7))
		2: ## near spooky hills + bare tree silhouettes
			var dark := _autumn_shift(Color("#180e28"), autumn)
			_ridge(img, 122.0, 9.0, 128.0, 4.0, dark, Color("#2c1c48"))
			for i in range(3):
				var tx := int(_hash01(i, 59) * TEX_W)
				for y in range(96, TEX_H):
					_px_wrap(img, tx, y, Color("#0c0618"))
				for b in range(3):
					for k in range(12):
						_px_wrap(img, tx + (k if b % 2 == 0 else -k), 96 + b * 6, Color("#0c0618"))

static func _art_water(img: Image, autumn: bool, layer: int) -> void:
	match layer:
		0: ## blue-green depth gradient with faint caustic rays
			_fill_vgrad(img, Color("#103058"), Color("#2c5878"))
			for i in range(4):
				var rx := 30 + int(_hash01(i, 61) * (TEX_W - 60))
				for y in range(TEX_H):
					var x := rx + int((float(y) / float(TEX_H)) * 24.0)
					for dx in range(-3, 4):
						_px_wrap(img, x + dx, y, Color("#58a0c0", 0.12))
		1: ## distant kelp silhouettes swaying (periodic => seamless)
			var kelp := _autumn_shift(Color("#184840"), autumn)
			for i in range(6):
				var bx := int(_hash01(i, 65) * TEX_W)
				for y in range(40 + int(_hash01(i, 66) * 20), TEX_H):
					var sway := int(8.0 * sin(TAU * float(y) / 96.0 + float(i)))
					_px_wrap(img, bx + sway, y, kelp)
		2: ## near swaying kelp fronds + bubbles
			var kelp := _autumn_shift(Color("#1c5848"), autumn)
			for i in range(5):
				var bx := int(_hash01(i, 69) * TEX_W)
				for y in range(70, TEX_H):
					var sway := int(12.0 * sin(TAU * float(y) / 128.0 + float(i) * 1.7))
					_px_wrap(img, bx + sway, y, kelp)
					if (y + i) % 9 == 0:
						_px_wrap(img, bx + sway + 4, y, Color("#a0d8e8", 0.5))

static func _art_star(img: Image, autumn: bool, layer: int) -> void:
	match layer:
		0: ## deep-space gradient + nebula blobs
			_fill_vgrad(img, Color("#06041c"), Color("#140c38"))
			for i in range(4):
				var nx := int(_hash01(i, 71) * TEX_W)
				var ny := 20 + int(_hash01(i, 72) * 90)
				var col: Color = [Color("#5038a0"), Color("#a03888"), Color("#3050b0")][i % 3]
				col.a = 0.35
				for dy in range(-14, 15):
					for dx in range(-26, 27):
						if float(dx * dx) / 676.0 + float(dy * dy) / 196.0 <= _hash01(nx + dy, ny) :
							_px_wrap(img, nx + dx, ny + dy, col)
		1: ## mid starfield
			for i in range(50):
				var sx := int(_hash01(i, 75) * TEX_W)
				var sy := int(_hash01(i, 76) * TEX_H)
				_px_wrap(img, sx, sy, Color("#ffffff") if i % 3 == 0 else Color("#c8c0f0"))
		2: ## bright near stars with cross sparkle
			for i in range(14):
				var sx := int(_hash01(i, 79) * TEX_W)
				var sy := int(_hash01(i, 80) * TEX_H)
				_disc(img, sx, sy, 2, Color("#ffffff"))
				for k in range(-6, 7):
					_px_wrap(img, sx + k, sy, Color("#f8f0c0", 0.5))
					_px_wrap(img, sx, sy + k, Color("#f8f0c0", 0.5))

static func _art_special(img: Image, autumn: bool, layer: int) -> void:
	match layer:
		0: ## vibrant sunset gradient + sun
			_fill_vgrad(img, Color("#f86890"), Color("#f8b848"))
			_disc(img, 128, 96, 26, Color("#fff0a0"))
		1: ## magenta distant hills
			var hill := _autumn_shift(Color("#a03888"), autumn)
			_ridge(img, 84.0, 12.0, 128.0, 1.5, hill, Color("#c858a8"))
		2: ## warm near hills with sparkle band
			var hill := _autumn_shift(Color("#702890"), autumn)
			_ridge(img, 116.0, 10.0, 256.0, 4.2, hill, Color("#9038b0"))
			for i in range(10):
				var sx := int(_hash01(i, 83) * TEX_W)
				_px_wrap(img, sx, 140 - int(_hash01(i, 84) * 6), Color("#f0a0e0", 0.7))

# ------------------------------------------------------------- integration

## Convenience: attach a backdrop under a Camera2D-following level root.
static func attach_to(node: Node2D, biome: String, autumn: bool = false) -> Node2D:
	var bg := build_parallax(biome, autumn)
	node.add_child(bg)
	return bg