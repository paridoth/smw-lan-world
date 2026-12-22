extends RefCounted
class_name PlayerSpriteBuilder

## M71 — Clean-room 16-bit procedural player sprite sheets + palette-swap rig.
## Every pixel is generated here (no ROM data). The base art uses canonical
## key colors so shaders/palette_swap.gdshader can recolor 16 LAN players:
##   KEY_PRIMARY (bright red) -> hat / shirt
##   KEY_SECONDARY (bright blue) -> overalls / cape trim
##   KEY_ACCENT (bright yellow) -> buttons / trim / glove piping

# Canonical indexed source colors baked into the base sprite (must match shader).
const KEY_PRIMARY := Color(0.973, 0.125, 0.125, 1.0) # hat / shirt
const KEY_SECONDARY := Color(0.063, 0.314, 0.973, 1.0) # overalls
const KEY_ACCENT := Color(0.973, 0.847, 0.125, 1.0) # buttons / trim
const KEY_SKIN := Color(0.973, 0.749, 0.596, 1.0)
const KEY_OUTLINE := Color(0.125, 0.078, 0.11, 1.0) # dark outline / eyes
const KEY_SHOE := Color(0.435, 0.235, 0.094, 1.0) # brown shoes
const KEY_WHITE := Color(0.965, 0.965, 0.965, 1.0)

const ANIMATIONS: Array[String] = [
	"idle", "walk", "run", "jump", "fall", "skid", "crouch", "spin", "swim", "climb"
]

## 16 distinct LAN player palettes (index 0..15). primary -> hat/shirt,
## secondary -> overalls, accent -> trim/buttons.
const PLAYER_PALETTES: Array[Dictionary] = [
	{"name": "Crimson", "primary": Color(0.87, 0.12, 0.16), "secondary": Color(0.13, 0.24, 0.55), "accent": Color(0.95, 0.85, 0.35)},
	{"name": "Emerald", "primary": Color(0.10, 0.62, 0.33), "secondary": Color(0.55, 0.30, 0.13), "accent": Color(0.98, 0.90, 0.45)},
	{"name": "Cobalt", "primary": Color(0.16, 0.32, 0.86), "secondary": Color(0.85, 0.80, 0.70), "accent": Color(0.98, 0.98, 0.92)},
	{"name": "Gold", "primary": Color(0.92, 0.72, 0.15), "secondary": Color(0.35, 0.22, 0.55), "accent": Color(0.99, 0.94, 0.60)},
	{"name": "Violet", "primary": Color(0.58, 0.22, 0.78), "secondary": Color(0.18, 0.14, 0.38), "accent": Color(0.90, 0.75, 0.98)},
	{"name": "Cyan", "primary": Color(0.12, 0.75, 0.82), "secondary": Color(0.60, 0.16, 0.30), "accent": Color(0.85, 0.98, 0.98)},
	{"name": "Tangerine", "primary": Color(0.94, 0.48, 0.12), "secondary": Color(0.20, 0.30, 0.62), "accent": Color(0.99, 0.85, 0.40)},
	{"name": "Rose", "primary": Color(0.90, 0.35, 0.55), "secondary": Color(0.35, 0.16, 0.42), "accent": Color(0.99, 0.88, 0.92)},
	{"name": "Mint", "primary": Color(0.45, 0.85, 0.60), "secondary": Color(0.16, 0.35, 0.30), "accent": Color(0.95, 0.99, 0.85)},
	{"name": "Indigo", "primary": Color(0.28, 0.22, 0.62), "secondary": Color(0.72, 0.60, 0.35), "accent": Color(0.80, 0.85, 0.98)},
	{"name": "Coral", "primary": Color(0.97, 0.50, 0.42), "secondary": Color(0.15, 0.42, 0.45), "accent": Color(0.99, 0.92, 0.80)},
	{"name": "Lime", "primary": Color(0.62, 0.86, 0.16), "secondary": Color(0.45, 0.20, 0.13), "accent": Color(0.96, 0.99, 0.70)},
	{"name": "Magenta", "primary": Color(0.85, 0.18, 0.68), "secondary": Color(0.20, 0.40, 0.20), "accent": Color(0.99, 0.80, 0.95)},
	{"name": "Teal", "primary": Color(0.10, 0.55, 0.55), "secondary": Color(0.75, 0.35, 0.20), "accent": Color(0.85, 0.95, 0.90)},
	{"name": "Amber", "primary": Color(0.86, 0.55, 0.10), "secondary": Color(0.30, 0.24, 0.22), "accent": Color(0.99, 0.90, 0.55)},
	{"name": "Slate", "primary": Color(0.45, 0.48, 0.55), "secondary": Color(0.22, 0.24, 0.30), "accent": Color(0.88, 0.90, 0.94)},
]

const FORM_SIZES := {"small": Vector2i(16, 20), "super": Vector2i(16, 28), "fire": Vector2i(16, 28), "cape": Vector2i(20, 28)}

# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Builds the full clean-room SpriteFrames rig for the given form.
static func build_sprite_frames(form: String = "small") -> SpriteFrames:
	assert(FORM_SIZES.has(form))
	var size: Vector2i = FORM_SIZES[form]
	var frames := SpriteFrames.new()
	frames.remove_animation("default")

	var counts := {"idle": 2, "walk": 3, "run": 3, "jump": 1, "fall": 1, "skid": 1, "crouch": 1, "spin": 4, "swim": 2, "climb": 2}
	for anim in ANIMATIONS:
		frames.add_animation(anim)
		var n: int = counts[anim]
		for i in range(n):
			var img := _render_frame(form, anim, i)
			var tex := ImageTexture.create_from_image(img)
			var atlas := AtlasTexture.new()
			atlas.atlas = tex
			frames.add_frame(anim, atlas)
		frames.set_animation_speed(anim, 12.0)
		frames.set_animation_loop(anim, anim in ["idle", "walk", "run", "swim", "climb"])
	return frames

## ShaderMaterial for PLAYER_PALETTES[palette_index % 16], pre-wired with the
## palette-swap shader so one sprite rig serves all 16 LAN players.
static func create_palette_material(palette_index: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/palette_swap.gdshader") as Shader
	var pal: Dictionary = PLAYER_PALETTES[palette_index % PLAYER_PALETTES.size()]
	mat.set_shader_parameter("primary_color", pal["primary"])
	mat.set_shader_parameter("secondary_color", pal["secondary"])
	mat.set_shader_parameter("accent_color", pal["accent"])
	return mat

## Convenience rig: AnimatedSprite2D with form sprites + palette material,
## nearest filtering for crisp pixels, playing 'idle'.
static func build_animated_player_sprite(form: String = "small", palette_index: int = 0) -> AnimatedSprite2D:
	var spr := AnimatedSprite2D.new()
	spr.name = "PlayerSprite"
	spr.sprite_frames = build_sprite_frames(form)
	spr.material = create_palette_material(palette_index)
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if spr.sprite_frames != null and spr.sprite_frames.has_animation("idle"):
		spr.play("idle")
	return spr

# ---------------------------------------------------------------------------
# Procedural pixel-art rendering
# ---------------------------------------------------------------------------

static func _render_frame(form: String, anim: String, phase: int) -> Image:
	var size: Vector2i = FORM_SIZES[form]
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var w := size.x

	# Pose parameters derived from animation + phase (leg/arm/body offsets).
	var leg_l := 0 # left leg x-shift
	var leg_r := 0
	var arm_y := 0 # arm vertical offset
	var body_dy := 0 # whole-body vertical squash/shift
	var lean := 0 # forward lean (run)
	var crouch_squash := false

	match anim:
		"idle":
			pass
		"walk":
			var stride := [1, 0, -1]
			leg_l = stride[phase % 3]
			leg_r = -stride[phase % 3]
			body_dy = -1 if phase == 1 else 0
		"run":
			lean = 1
			var fast := [2, 0, -2]
			leg_l = fast[phase % 3]
			leg_r = -fast[phase % 3]
			body_dy = -1
		"jump":
			leg_l = 1
			leg_r = 1
			arm_y = -2
		"fall":
			arm_y = -3
			leg_l = -1
		"skid":
			lean = -1
			arm_y = -1
		"crouch":
			crouch_squash = true
		"spin":
			# Cape spin: cape whips around in 4 phases.
			pass
		"swim":
			arm_y = (phase % 2) * 2 - 1
			leg_l = phase % 2
			leg_r = 1 - leg_l
		"climb":
			arm_y = (phase % 2) * -2

	var tall := form != "small" and not crouch_squash
	_draw_body(img, w, form == "cape", anim, phase, leg_l, leg_r, arm_y, body_dy, lean, tall, crouch_squash)
	return img

static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)

static func _rect(img: Image, x: int, y: int, rw: int, rh: int, c: Color) -> void:
	for yy in range(rh):
		for xx in range(rw):
			_px(img, x + xx, y + yy, c)

## Core 16-bit humanoid. Coordinates are anchored so the feet sit on the last
## row and the sprite is horizontally centered.
static func _draw_body(img: Image, w: int, cape: bool, anim: String, phase: int,
		leg_l: int, leg_r: int, arm_y: int, body_dy: int, lean: int, tall: bool, crouch_squash: bool) -> void:
	var h := img.get_height()
	var cx := w / 2 # sprite center column

	if cape and anim == "spin":
		# Cape whips across the body over 4 frames.
		var reach: int = [7, 5, -6, -8][phase % 4]
		for i in range(1, absi(reach) + 1):
			_px(img, cx - 2 + (i if reach > 0 else -i), h - 16 - i / 3, KEY_SECONDARY)
			_px(img, cx - 2 + (i if reach > 0 else -i), h - 15 - i / 3, Color(0.9, 0.9, 0.95))

	var top := h - 20 if not tall and not crouch_squash else (h - 28 if tall and not crouch_squash else h - 14)
	if tall:
		top = h - 27 + body_dy + (3 if crouch_squash else 0)
	elif crouch_squash:
		top = h - 12

	var head_w := 6 if not tall else 8
	var head_x := cx - head_w / 2 + lean

	# --- Hat (KEY_PRIMARY) ---
	_rect(img, head_x + 1, top, head_w - 2, 2, KEY_PRIMARY)
	_rect(img, head_x, top + 2, head_w + 1, 1, KEY_PRIMARY) # brim
	if crouch_squash:
		top += 1

	# --- Head / face (skin) + eye + outline ---
	_rect(img, head_x + 1, top + 3, head_w - 1, 3, KEY_SKIN)
	_px(img, head_x + head_w - 1, top + 4, KEY_OUTLINE) # eye
	_px(img, head_x + head_w, top + 5, KEY_SKIN) # nose bump
	_rect(img, head_x, top + 4, 1, 2, KEY_OUTLINE) # back hair

	# --- Torso: shirt (KEY_PRIMARY) + overalls (KEY_SECONDARY) ---
	var torso_top := top + 6
	if tall:
		_rect(img, cx - 4 + lean, torso_top, 9, 4, KEY_PRIMARY) # shirt / shoulders
	else:
		_rect(img, cx - 3 + lean, torso_top, 7, 4, KEY_PRIMARY)
	var ov_y := torso_top + (2 if tall else 3)
	var ov_w := 8 if tall else 6
	_rect(img, cx - ov_w / 2, ov_y, ov_w, h - ov_y - 3, KEY_SECONDARY) # overalls
	_px(img, cx - 2, torso_top + 2, KEY_ACCENT) # button / trim
	_px(img, cx + 2, torso_top + 2, KEY_ACCENT)

	# --- Arms (shirt color sleeves, skin hands) ---
	var arm_x := cx + ov_w / 2 if lean >= 0 else cx - ov_w / 2 - 2
	_rect(img, arm_x, torso_top + 1 + arm_y, 2, 3, KEY_PRIMARY)
	_px(img, arm_x, torso_top + 4 + arm_y, KEY_SKIN)
	var arm_x2 := cx - ov_w / 2 - 2 if lean >= 0 else cx + ov_w / 2
	_rect(img, arm_x2, torso_top + 1 - arm_y, 2, 3, KEY_PRIMARY)
	_px(img, arm_x2, torso_top + 4 - arm_y, KEY_SKIN)

	# --- Legs (overalls) + shoes ---
	var leg_top := h - 4
	_rect(img, cx - 3 + leg_l, leg_top, 2, 2, KEY_SECONDARY)
	_rect(img, cx + 1 + leg_r, leg_top, 2, 2, KEY_SECONDARY)
	_px(img, cx - 4 + leg_l, h - 2, KEY_SHOE) # shoes flare forward/back
	_rect(img, cx - 3 + leg_l, h - 2, 3, 1, KEY_SHOE)
	_rect(img, cx + leg_r, h - 2, 3, 1, KEY_SHOE)
	_px(img, cx + 3 + leg_r, h - 2, KEY_SHOE)

	if cape and anim != "spin":
		# Flowing cape trailing behind (left side), key secondary + highlight.
		for i in range(6):
			var sway: int = phase % 3 if anim == "walk" else 0
			_rect(img, cx - 5 - i / 2, torso_top + 1 + i + (i if sway > 0 else 0), 2, 2, KEY_SECONDARY)
			_px(img, cx - 5 - i / 2, torso_top + 1 + i + (i if sway > 0 else 0), Color(0.85, 0.85, 0.9))