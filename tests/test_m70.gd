extends SceneTree

## M70 — Multi-layer parallax backdrops per biome. Verifies:
##   - ParallaxBgBuilder builds valid 3-layer Parallax2D rigs for all 9
##     biomes + the autumn variant of each
##   - every layer has a non-null 256x144 texture scaled 2.5x and repeat_size.x == 640
##   - scroll_scale.x strictly increases Far < Mid < Near per rig
##   - meadow/castle/cave/autumn-meadow produce visually distinct pixels
##   - all rigs free cleanly with zero script errors

const BUILDER_PATH := "res://scripts/art/parallax_bg_builder.gd"

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

# Frame-2 runner: let the tree settle before building rigs.
func _physics_process(_delta: float) -> bool:
	if _ran:
		return true
	_frames += 1
	if _frames < 2:
		return false
	_ran = true
	var Builder := load(BUILDER_PATH)
	assert(Builder != null)

	# --- static metadata helpers -----------------------------------------
	var scales: Array[Vector2] = Builder.get_layer_scroll_scales()
	_check(scales.size() == 3 and scales[0].x < scales[1].x and scales[1].x < scales[2].x,
		"scroll scales strictly increasing")
	var biomes: Array[String] = Builder.get_supported_biomes()
	_check(biomes.size() == 9, "9 supported biomes")

	# --- build + validate every biome ------------------------------------
	var samples: Dictionary = {}
	for biome in Builder.get_supported_biomes():
		for autumn in [false, true]:
			var rig: Node2D = Builder.build_parallax(biome, autumn)
			var tag := "%s%s" % [biome, "_autumn" if autumn else ""]

			_check(rig.name == "ParallaxBackdrop", "%s: container name" % tag)
			_check(rig.get_meta("biome") == biome and rig.get_meta("autumn") == autumn,
				"%s: metadata stored" % tag)
			_check(rig.get_child_count() == 3, "%s: has 3 layers" % tag)

			var prev_x := -1.0
			var layer_names := ["FarLayer", "MidLayer", "NearLayer"]
			for i in range(3):
				var layer = rig.get_child(i)
				_check(layer is Parallax2D and layer.name == layer_names[i],
					"%s: layer %d is Parallax2D '%s'" % [tag, i, layer_names[i]])
				var sc: Vector2 = layer.scroll_scale
				_check(sc.x > prev_x, "%s: layer %d scroll_scale.x increasing" % [tag, i])
				prev_x = sc.x
				var rs: Vector2 = layer.repeat_size
				_check(rs.x == 640.0 and rs.y == 0.0, "%s: repeat_size (640,0)" % tag)
				_check(layer.get_child_count() == 1, "%s: layer sprite child" % tag)
				var spr: Sprite2D = layer.get_child(0)
				_check(spr.scale == Vector2(2.5, 2.5), "%s: layer sprite scale 2.5x" % tag)
				var tex := spr.texture
				_check(tex != null, "%s: layer texture non-null" % tag)
				if tex != null:
					_check(tex.get_width() == 256 and tex.get_height() == 144,
						"%s: texture is 256x144" % tag)

			rig.free()

	# --- cross-biome pixel distinctness -----------------------------------
	# Sample opaque near-layer pixels: meadow hill grass, castle battlement
	# stone, cave floor rock — plus the autumn (amber) variant of meadow.
	var sample_pts := {"meadow": Vector2i(128, 135), "castle": Vector2i(40, 120), "cave": Vector2i(10, 136)}
	for biome in ["meadow", "castle", "cave"]:
		var rig: Node2D = Builder.build_parallax(biome)
		var tex := (rig.get_child(2).get_child(0) as Sprite2D).texture
		_check(tex != null, "%s: sample texture exists" % biome)
		if tex != null:
			samples[biome] = tex.get_image().get_pixel(sample_pts[biome].x, sample_pts[biome].y)
		rig.free()
	var autumn_rig: Node2D = Builder.build_parallax("meadow", true)
	var autumn_tex := (autumn_rig.get_child(2).get_child(0) as Sprite2D).texture
	_check(autumn_tex != null, "autumn: sample texture exists")
	if autumn_tex != null:
		samples["autumn"] = autumn_tex.get_image().get_pixel(128, 135)
	autumn_rig.free()

	var keys: Array[String] = []
	for k in ["meadow", "castle", "cave", "autumn"]:
		_check(samples.has(k), "%s sample captured" % k)
		if samples.has(k):
			keys.append(k)
	for a in range(keys.size()):
		for b in range(a + 1, keys.size()):
			_check(samples[keys[a]] != samples[keys[b]],
				"%s vs %s pixels distinct" % [keys[a], keys[b]])

	if _ok:
		print("PASS: M70")
		quit(0)
	else:
		push_error("M70 FAILED")
		quit(1)
	return true

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_ok = false
		push_error("FAIL: " + msg)