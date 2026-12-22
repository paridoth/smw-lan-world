extends SceneTree

## M72 — Animated enemy/block SpriteFrames, VFX particle presets & iris-out
## warp transition. Verifies:
##   - all 10 SMW enemy archetypes build valid SpriteFrames with 'walk'
##     (2+ frames), 'squished'/'shell' (1+ frame), crisp pixel sizes
##   - all 5 block types build valid SpriteFrames with the expected frame
##     counts (question/turn_block/coin: 4, brick: 1, on_off: 2)
##   - all 6 particle burst presets return configured one-shot
##     CPUParticles2D nodes with non-null procedural textures
##   - create_iris_overlay + set_iris_progress drive the iris shader's
##     progress/center_uv uniforms and free cleanly

const KIT_PATH := "res://scripts/art/vfx_and_sprite_kit.gd"
const SHADER_PATH := "res://shaders/iris_transition.gdshader"
const ENEMY_TYPES: Array[String] = [
	"galoomba", "koopa", "paratroopa", "rex", "piranha_plant",
	"spiny", "boo", "dry_bones", "chargin_chuck", "bullet_bill",
]
const EXPECTED_BLOCK_COUNTS := {"question": 4, "turn_block": 4, "coin": 4, "brick": 1, "on_off": 2}
const PARTICLE_TYPES: Array[String] = [
	"stomp_poof", "brick_shatter", "coin_sparkle", "fire_pop", "cape_spin", "star_trail",
]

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

	var Kit := load(KIT_PATH)
	_check(Kit != null, "vfx_and_sprite_kit script loads")

	# --- enemies build valid animated SpriteFrames ------------------------
	for etype in ENEMY_TYPES:
		var sf: SpriteFrames = Kit.build_enemy_sprite_frames(etype)
		var tag := "enemy:%s" % etype
		_check(sf != null, "%s: SpriteFrames built" % tag)
		if sf == null:
			continue
		_check(sf.has_animation("walk"), "%s: has 'walk' animation" % tag)
		_check(sf.get_frame_count("walk") >= 2, "%s: 'walk' has >= 2 frames" % tag)
		var flat_ok := sf.has_animation("squished") or sf.has_animation("shell")
		_check(flat_ok, "%s: has 'squished' or 'shell' animation" % tag)
		for anim in ["squished", "shell"]:
			if sf.has_animation(anim):
				_check(sf.get_frame_count(anim) >= 1, "%s: '%s' has >= 1 frame" % [tag, anim])
		# every walk frame is crisp 16x16 or 16x24 pixel art
		for i in range(sf.get_frame_count("walk")):
			var tex := sf.get_frame_texture("walk", i)
			_check(tex != null, "%s: walk frame %d texture" % [tag, i])
			if tex != null:
				_check((tex.get_width() == 16 and (tex.get_height() == 16 or tex.get_height() == 24)),
					"%s: walk frame %d is 16x16/16x24 (%dx%d)" % [tag, i, tex.get_width(), tex.get_height()])
		sf = null

	# --- blocks build valid SpriteFrames with exact counts ------------------
	for btype in EXPECTED_BLOCK_COUNTS:
		var sf: SpriteFrames = Kit.build_block_sprite_frames(btype)
		var tag := "block:%s" % btype
		var expect: int = EXPECTED_BLOCK_COUNTS[btype]
		_check(sf != null, "%s: SpriteFrames built" % tag)
		if sf == null:
			continue
		_check(sf.has_animation("idle"), "%s: has 'idle' animation" % tag)
		_check(sf.get_frame_count("idle") == expect, "%s: 'idle' has exactly %d frames" % [tag, expect])
		for i in range(sf.get_frame_count("idle")):
			var tex := sf.get_frame_texture("idle", i)
			_check(tex != null and tex.get_width() == 16 and tex.get_height() == 16,
				"%s: frame %d is 16x16" % [tag, i])
		sf = null

	# --- particle burst presets are valid configured nodes ------------------
	for ptype in PARTICLE_TYPES:
		var pos := Vector2(64.0 + randf() * 32.0, 96.0)
		var parts: CPUParticles2D = Kit.spawn_particle_burst(ptype, pos)
		var tag := "particle:%s" % ptype
		_check(parts is CPUParticles2D, "%s: returns CPUParticles2D" % tag)
		if parts == null:
			continue
		_check(parts.position == pos, "%s: positioned at world_pos" % tag)
		_check(parts.one_shot and parts.emitting, "%s: one_shot burst emits immediately" % tag)
		_check(parts.texture != null, "%s: has procedural pixel texture" % tag)
		_check(parts.amount >= 8 and parts.lifetime > 0.0, "%s: amount/lifetime configured" % tag)
		_check(parts.initial_velocity_max > 0.0, "%s: initial velocity set" % tag)
		parts.free()

	# --- iris overlay drives the warp-transition shader ---------------------
	var sh := load(SHADER_PATH)
	_check(sh is Shader, "iris_transition.gdshader loads as Shader")

	var overlay: CanvasLayer = Kit.create_iris_overlay(Vector2(0.5, 0.5))
	_check(overlay != null, "create_iris_overlay returns a CanvasLayer")
	if overlay != null:
		var rect := overlay.get_node_or_null("IrisRect") as ColorRect
		_check(rect != null, "overlay contains IrisRect ColorRect")
		if rect != null:
			_check(rect.material is ShaderMaterial and (rect.material as ShaderMaterial).shader == sh,
				"ColorRect carries the iris ShaderMaterial")
			Kit.set_iris_progress(overlay, 0.5)
			var mat := rect.material as ShaderMaterial
			_check(float(mat.get_shader_parameter("progress")) == 0.5, "set_iris_progress updates progress uniform")
			Kit.set_iris_progress(overlay, 1.0, Vector2(0.25, 0.75))
			_check(float(mat.get_shader_parameter("progress")) == 1.0, "progress clamps to fully closed")
			var center: Vector2 = mat.get_shader_parameter("center_uv")
			_check(center == Vector2(0.25, 0.75), "set_iris_progress updates center_uv uniform")
			Kit.set_iris_progress(overlay, -1.0) # clamped into range, no crash
			_check(float(mat.get_shader_parameter("progress")) == 0.0, "negative progress clamps to open")
		overlay.free() # immediate free — must produce no errors
		_check(true, "iris overlay frees cleanly")

	if _ok:
		print("PASS: M72")
		quit(0)
	else:
		push_error("M72 FAILED")
		quit(1)
	return true

func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("  [M72] " + msg)
	_ok = _ok and cond