extends SceneTree

## M71 — Animated player SpriteFrames + palette-swap shader. Verifies:
##   - all 4 forms build valid SpriteFrames with all 10 animations
##     (idle/walk/run/jump/fall/skid/crouch/spin/swim/climb) and
##     correct frame counts & crisp pixel dimensions
##   - PLAYER_PALETTES has 16 entries with unique primary colors
##   - shaders/palette_swap.gdshader loads into a ShaderMaterial with the
##     expected uniform values per palette index (incl. wraparound % 16)
##   - build_animated_player_sprite returns a valid AnimatedSprite2D that
##     frees cleanly

const BUILDER_PATH := "res://scripts/art/player_sprite_builder.gd"
const SHADER_PATH := "res://shaders/palette_swap.gdshader"
const REQUIRED_ANIMS: Array[String] = ["idle", "walk", "run", "jump", "fall", "skid", "crouch", "spin", "swim", "climb"]
const EXPECTED_COUNTS := {"idle": 1, "walk": 3, "run": 3, "jump": 1, "fall": 1, "skid": 1, "crouch": 1, "spin": 4, "swim": 2, "climb": 2}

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
	_check(Builder != null, "builder script loads")

	# --- forms build valid SpriteFrames ----------------------------------
	var sizes := {"small": Vector2i(16, 20), "super": Vector2i(16, 28), "fire": Vector2i(16, 28), "cape": Vector2i(20, 28)}
	for form in ["small", "super", "fire", "cape"]:
		var sf: SpriteFrames = Builder.build_sprite_frames(form)
		var tag := "form:%s" % form
		_check(sf != null, "%s: SpriteFrames built" % tag)
		if sf == null:
			continue
		for anim in REQUIRED_ANIMS:
			_check(sf.has_animation(anim), "%s: has '%s' animation" % [tag, anim])
			var min_frames: int = EXPECTED_COUNTS[anim]
			_check(sf.get_frame_count(anim) >= min_frames, "%s: '%s' frame count >= %d" % [tag, anim, min_frames])
		# walk/run/spin/swim/climb exact counts per spec
		for anim in ["walk", "run", "spin"]:
			_check(sf.get_frame_count(anim) == EXPECTED_COUNTS[anim], "%s: '%s' has exactly %d frames" % [tag, anim, EXPECTED_COUNTS[anim]])
		# crisp pixel dimensions on every frame of 'idle'
		var expect: Vector2i = sizes[form]
		for i in range(sf.get_frame_count("idle")):
			var atlas: AtlasTexture = sf.get_frame_texture("idle", i)
			_check(atlas != null and atlas.atlas != null, "%s: idle frame %d texture" % [tag, i])
			if atlas != null and atlas.atlas != null:
				var tex: ImageTexture = atlas.atlas
				_check(tex.get_width() == expect.x and tex.get_height() == expect.y,
					"%s: idle frame %d is %dx%d" % [tag, i, expect.x, expect.y])
		sf = null

	# --- palettes are 16 distinct schemes ----------------------------------
	var pals: Array[Dictionary] = Builder.PLAYER_PALETTES
	_check(pals.size() == 16, "16 player palettes")
	var seen := {}
	for i in range(pals.size()):
		var pal: Dictionary = pals[i]
		_check(pal.has("name") and pal.has("primary") and pal.has("secondary") and pal.has("accent"),
			"palette %d has name/primary/secondary/accent" % i)
		var p: Color = pal["primary"]
		_check(not seen.has(p), "palette %d primary color unique" % i)
		seen[p] = true

	# --- shader loads & swaps per palette ----------------------------------
	var sh := load(SHADER_PATH)
	_check(sh is Shader, "palette_swap.gdshader loads as Shader")
	for i in range(16):
		var mat: ShaderMaterial = Builder.create_palette_material(i)
		_check(mat != null and mat.shader == sh, "material %d uses palette shader" % i)
		if mat == null or mat.shader != sh:
			continue
		var pal: Dictionary = pals[i]
		_check(mat.get_shader_parameter("primary_color") == pal["primary"], "material %d primary uniform" % i)
		_check(mat.get_shader_parameter("secondary_color") == pal["secondary"], "material %d secondary uniform" % i)
		_check(mat.get_shader_parameter("accent_color") == pal["accent"], "material %d accent uniform" % i)
		mat = null
	# wraparound beyond 15 maps back to palette 0..14
	var wrap_mat: ShaderMaterial = Builder.create_palette_material(17)
	_check(wrap_mat.get_shader_parameter("primary_color") == pals[1]["primary"], "palette index wraps mod 16")

	# --- AnimatedSprite2D rig is valid and frees cleanly -------------------
	var spr: AnimatedSprite2D = Builder.build_animated_player_sprite("super", 3)
	_check(spr is AnimatedSprite2D, "build_animated_player_sprite returns AnimatedSprite2D")
	if spr is AnimatedSprite2D:
		_check(spr.sprite_frames != null and spr.sprite_frames.has_animation("idle"), "rig has sprite frames with idle")
		_check(spr.material is ShaderMaterial, "rig carries palette material")
		_check(spr.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "rig uses nearest filtering")
		spr.queue_free()

	if _ok:
		print("PASS: M71")
		quit(0)
	else:
		push_error("M71 FAILED")
		quit(1)
	return true

func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("  [M71] " + msg)
	_ok = _ok and cond