extends RefCounted

## M72 — Clean-room 16-bit procedural enemy/block SpriteFrames, retro VFX
## particle presets, and the SMW circular Iris-Out warp transition overlay.
## Every pixel is generated here (zero ROM data).

# ---------------------------------------------------------------------------
# Palettes (clean-room, SMW-inspired key colors)
# ---------------------------------------------------------------------------
const C_TRANSPARENT := Color(0, 0, 0, 0)
const C_BLACK := Color(0.10, 0.08, 0.12, 1.0)
const C_WHITE := Color(0.96, 0.96, 0.94, 1.0)
const C_OFFWHITE := Color(0.82, 0.82, 0.78, 1.0)
const C_RED := Color(0.90, 0.22, 0.16, 1.0)
const C_DARKRED := Color(0.58, 0.10, 0.10, 1.0)
const C_GREEN := Color(0.24, 0.72, 0.22, 1.0)
const C_DARKGREEN := Color(0.10, 0.45, 0.16, 1.0)
const C_SHELL_GREEN := Color(0.35, 0.80, 0.30, 1.0)
const C_YELLOW := Color(0.98, 0.84, 0.20, 1.0)
const C_GOLD := Color(0.92, 0.66, 0.12, 1.0)
const C_ORANGE := Color(0.94, 0.52, 0.14, 1.0)
const C_BROWN := Color(0.58, 0.34, 0.16, 1.0)
const C_DARKBROWN := Color(0.36, 0.20, 0.10, 1.0)
const C_GRAY := Color(0.55, 0.55, 0.60, 1.0)
const C_BLUE := Color(0.16, 0.34, 0.86, 1.0)

# ---------------------------------------------------------------------------
# Enemy frame sizes (SMW archetypes: 16x16 small bodies, 16x24 tall bodies)
# ---------------------------------------------------------------------------
const ENEMY_SIZES := {
	"galoomba": Vector2i(16, 16),
	"koopa": Vector2i(16, 24),
	"paratroopa": Vector2i(16, 24),
	"rex": Vector2i(16, 24),
	"piranha_plant": Vector2i(16, 24),
	"spiny": Vector2i(16, 16),
	"boo": Vector2i(16, 16),
	"dry_bones": Vector2i(16, 24),
	"chargin_chuck": Vector2i(16, 16),
	"bullet_bill": Vector2i(16, 16),
}

const BLOCK_SIZES := {
	"question": Vector2i(16, 16),
	"turn_block": Vector2i(16, 16),
	"coin": Vector2i(16, 16),
	"brick": Vector2i(16, 16),
	"on_off": Vector2i(16, 16),
}

const BLOCK_FRAME_COUNTS := {"question": 4, "turn_block": 4, "coin": 4, "brick": 1, "on_off": 2}

# ---------------------------------------------------------------------------
# Public API — enemies
# ---------------------------------------------------------------------------

## Clean-room animated SpriteFrames for a classic SMW enemy archetype.
## Every type gets a 'walk' animation (2+ frames) plus 'squished'; shell
## types additionally get a 'shell' animation.
static func build_enemy_sprite_frames(enemy_type: String) -> SpriteFrames:
	assert(ENEMY_SIZES.has(enemy_type))
	var size: Vector2i = ENEMY_SIZES[enemy_type]
	var anims := {"walk": 2, "squished": 1}
	if enemy_type in ["koopa", "paratroopa", "spiny"]:
		anims["shell"] = 1 # tucked-in shell state

	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	for anim in anims:
		frames.add_animation(anim)
		var n: int = anims[anim]
		for i in range(n):
			var img := _render_enemy_frame(enemy_type, anim, i)
			frames.add_frame(anim, ImageTexture.create_from_image(img))
		frames.set_animation_speed(anim, 8.0)
		frames.set_animation_loop(anim, anim == "walk")
	assert(frames.has_animation("walk"))
	return frames

# ---------------------------------------------------------------------------
# Public API — blocks
# ---------------------------------------------------------------------------

## Clean-room animated SpriteFrames for SMW interactable blocks:
## question (4-frame shimmer), turn_block (4-frame spin), coin (4-frame
## spin), brick (1 frame), on_off / P-switch style (2 frames).
static func build_block_sprite_frames(block_type: String) -> SpriteFrames:
	assert(BLOCK_SIZES.has(block_type))
	var size: Vector2i = BLOCK_SIZES[block_type]
	var count: int = BLOCK_FRAME_COUNTS[block_type]

	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	frames.add_animation("idle")
	for i in range(count):
		var img := _render_block_frame(block_type, i)
		assert(img.get_width() == size.x and img.get_height() == size.y)
		frames.add_frame("idle", ImageTexture.create_from_image(img))
	frames.set_animation_speed("idle", 8.0)
	frames.set_animation_loop("idle", true)
	return frames

# ---------------------------------------------------------------------------
# Public API — particle VFX
# ---------------------------------------------------------------------------

const PARTICLE_PRESETS := {
	"stomp_poof": {"amount": 14, "lifetime": 0.35, "velocity": 70.0, "gravity": Vector2(0, -60), "scale": 1.0, "color": C_OFFWHITE, "shape": "puff"},
	"brick_shatter": {"amount": 18, "lifetime": 0.7, "velocity": 220.0, "gravity": Vector2(0, 900), "scale": 1.5, "color": C_BROWN, "shape": "square"},
	"coin_sparkle": {"amount": 10, "lifetime": 0.45, "velocity": 120.0, "gravity": Vector2(0, 60), "scale": 1.0, "color": C_YELLOW, "shape": "spark"},
	"fire_pop": {"amount": 16, "lifetime": 0.5, "velocity": 180.0, "gravity": Vector2(0, -40), "scale": 2.0, "color": C_ORANGE, "shape": "square"},
	"cape_spin": {"amount": 12, "lifetime": 0.4, "velocity": 150.0, "gravity": Vector2(0, 0), "scale": 1.0, "color": C_WHITE, "shape": "puff"},
	"star_trail": {"amount": 8, "lifetime": 0.6, "velocity": 90.0, "gravity": Vector2(0, -120), "scale": 1.5, "color": C_GOLD, "shape": "star"},
}

## Spawns a configured one-shot CPUParticles2D burst at world_pos using the
## given retro VFX preset ('stomp_poof', 'brick_shatter', 'coin_sparkle',
## 'fire_pop', 'cape_spin', 'star_trail').
static func spawn_particle_burst(effect_type: String, world_pos: Vector2) -> CPUParticles2D:
	assert(PARTICLE_PRESETS.has(effect_type))
	var p: Dictionary = PARTICLE_PRESETS[effect_type]

	var particles := CPUParticles2D.new()
	particles.name = "Vfx_%s" % effect_type
	particles.position = world_pos
	particles.one_shot = true
	particles.emitting = true
	particles.explosiveness = 1.0
	particles.amount = int(p["amount"])
	particles.lifetime = float(p["lifetime"])
	particles.direction = Vector2(0, -1) # default upward bias; spread makes it radial-ish
	particles.spread = 180.0
	particles.initial_velocity_min = float(p["velocity"]) * 0.6
	particles.initial_velocity_max = float(p["velocity"])
	particles.gravity = p["gravity"]
	particles.scale_amount_min = float(p["scale"])
	particles.scale_amount_max = float(p["scale"]) * 1.5
	particles.color = p["color"]
	particles.texture = _pixel_texture(String(p["shape"]))
	particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return particles

# ---------------------------------------------------------------------------
# Public API — iris warp transition overlay
# ---------------------------------------------------------------------------

## Builds a CanvasLayer with a full-rect ColorRect driven by the iris
## transition shader (see shaders/iris_transition.gdshader).
static func create_iris_overlay(center_uv: Vector2 = Vector2(0.5, 0.5)) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "IrisOverlay"
	layer.layer = 16 # above world + HUD layers

	var rect := ColorRect.new()
	rect.name = "IrisRect"
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.color = C_WHITE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/iris_transition.gdshader") as Shader
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("center_uv", center_uv)
	rect.material = mat
	layer.add_child(rect)
	return layer

## Tweens the iris overlay toward `progress` (0 = open, 1 = closed),
## optionally re-centering the iris hole at center_uv.
static func set_iris_progress(overlay: CanvasLayer, progress: float, center_uv: Vector2 = Vector2(0.5, 0.5)) -> void:
	if overlay == null:
		return
	var rect := overlay.get_node_or_null("IrisRect") as ColorRect
	if rect == null or rect.material == null:
		return
	rect.material.set_shader_parameter("progress", clampf(progress, 0.0, 1.0))
	rect.material.set_shader_parameter("center_uv", center_uv)

# ---------------------------------------------------------------------------
# Procedural enemy rendering
# ---------------------------------------------------------------------------

static func _render_enemy_frame(enemy_type: String, anim: String, phase: int) -> Image:
	var size: Vector2i = ENEMY_SIZES[enemy_type]
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(C_TRANSPARENT)
	match enemy_type:
		"galoomba": _draw_galoomba(img, anim, phase)
		"koopa": _draw_koopa(img, anim, phase)
		"paratroopa": _draw_paratroopa(img, anim, phase)
		"rex": _draw_rex(img, anim, phase)
		"piranha_plant": _draw_piranha(img, anim, phase)
		"spiny": _draw_spiny(img, anim, phase)
		"boo": _draw_boo(img, anim, phase)
		"dry_bones": _draw_dry_bones(img, anim, phase)
		"chargin_chuck": _draw_chuck(img, anim, phase)
		"bullet_bill": _draw_bullet_bill(img, anim, phase)
	return img

static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)

static func _rect(img: Image, x: int, y: int, rw: int, rh: int, c: Color) -> void:
	for yy in range(rh):
		for xx in range(rw):
			_px(img, x + xx, y + yy, c)

## Two-pixel eye pair (white sclera + dark pupil), facing right.
static func _eyes(img: Image, x: int, y: int) -> void:
	_rect(img, x, y, 2, 2, C_WHITE)
	_px(img, x + 1, y, C_BLACK)
	_px(img, x + 1, y + 1, C_BLACK)

# --- Galoomba: round brown/orange body, shuffling feet, squishable ---------
static func _draw_galoomba(img: Image, anim: String, phase: int) -> void:
	if anim == "squished":
		_rect(img, 3, 12, 10, 4, C_ORANGE)
		_rect(img, 5, 13, 6, 2, C_DARKBROWN)
		return
	var f := phase % 2 # foot shuffle
	# dome body
	_rect(img, 5, 4, 6, 2, C_ORANGE)
	_rect(img, 4, 6, 8, 3, C_ORANGE)
	_rect(img, 3, 9, 10, 4, C_ORANGE)
	_rect(img, 6, 5, 2, 1, Color(1.0, 0.75, 0.4)) # top highlight
	# determined eyes + scowl
	_eyes(img, 5, 7)
	_eyes(img, 9, 7)
	_rect(img, 6, 10, 4, 1, C_BLACK)
	# feet alternate forward/back
	_rect(img, 2 + f, 13, 5, 2, C_DARKBROWN)
	_rect(img, 9 - f, 13, 5, 2, C_DARKBROWN)

# --- Koopa Troopa: head above a green shell, walking feet ------------------
static func _draw_koopa(img: Image, anim: String, phase: int) -> void:
	if anim == "shell":
		# tucked-in shell: rounded carapace resting on the ground
		_rect(img, 4, 12, 8, 6, C_SHELL_GREEN)
		_rect(img, 3, 13, 10, 4, C_SHELL_GREEN)
		_rect(img, 5, 13, 6, 3, C_DARKGREEN) # shell rim pattern
		_rect(img, 4, 17, 8, 1, C_GOLD)
		return
	var f := phase % 2
	var bob := -1 if f == 1 else 0 # head bob while walking
	# head + beak (right-facing)
	_rect(img, 8, 2 + bob, 5, 4, Color(0.98, 0.88, 0.55))
	_eyes(img, 10, 3 + bob)
	_rect(img, 13, 4 + bob, 2, 1, Color(0.98, 0.88, 0.55)) # snout
	# neck
	_rect(img, 8, 6 + bob, 3, 2, Color(0.98, 0.88, 0.55))
	# shell body
	_rect(img, 4, 8, 9, 7, C_SHELL_GREEN)
	_rect(img, 3, 10, 10, 5, C_SHELL_GREEN)
	_rect(img, 5, 10, 6, 3, C_DARKGREEN) # scute pattern
	_rect(img, 4, 14, 8, 1, C_GOLD) # shell skirt
	# alternating feet
	_rect(img, 3 + f, 17, 4, 2, Color(0.98, 0.88, 0.55))
	_rect(img, 9 - f, 17, 4, 2, Color(0.98, 0.88, 0.55))

# --- Paratroopa: koopa with flapping wings ---------------------------------
static func _draw_paratroopa(img: Image, anim: String, phase: int) -> void:
	if anim == "shell":
		_draw_koopa(img, "shell", phase)
		return
	var f := phase % 2
	_draw_koopa(img, "walk", phase)
	# wing flaps up (frame 0) / down (frame 1) behind the shell
	if f == 0:
		_rect(img, 1, 5, 3, 2, C_WHITE)
		_px(img, 0, 4, C_OFFWHITE)
	else:
		_rect(img, 1, 9, 3, 2, C_WHITE)
		_px(img, 0, 11, C_OFFWHITE)

# --- Rex: big-headed red T-rex analogue, stomping walk ---------------------
static func _draw_rex(img: Image, anim: String, phase: int) -> void:
	if anim == "squished":
		_rect(img, 2, 18, 12, 6, C_RED)
		_rect(img, 4, 19, 8, 2, C_DARKRED)
		return
	var f := phase % 2
	var lunge := -1 if f == 0 else 0
	# huge head with white teeth
	_rect(img, 5, 3 + lunge, 9, 6, C_RED)
	_rect(img, 8, 4 + lunge, 2, 2, C_WHITE) # eye
	_px(img, 9, 5 + lunge, C_BLACK)
	# open/closed jaw (mouth alternates with the walk cycle)
	var jaw := 1 if f == 0 else 2
	_rect(img, 11, 6 + lunge, 4, jaw, C_DARKRED)
	for i in range(3):
		_px(img, 11 + i * 2, 6 + jaw + lunge - (jaw - 1), C_WHITE) # teeth
	# small arms
	_rect(img, 6, 11 + lunge, 2, 2, C_RED)
	# fat body + tail
	_rect(img, 4, 9, 8, 7, C_RED)
	_rect(img, 5, 11, 5, 4, Color(0.98, 0.88, 0.65)) # belly
	_rect(img, 1, 13 - lunge, 3, 2, C_DARKRED) # tail kicks back
	# stomping feet
	_rect(img, 4 + f * 2, 17, 4, 5 - (f * 2), C_RED)
	_rect(img, 9 - f, 18, 4, 4, C_DARKRED)

# --- Piranha Plant: bobbing head, mouth opens/closes -----------------------
static func _draw_piranha(img: Image, anim: String, phase: int) -> void:
	if anim == "squished":
		_rect(img, 3, 20, 10, 4, C_DARKGREEN)
		_rect(img, 5, 19, 6, 2, C_GREEN)
		return
	var f := phase % 2
	var bob := -1 if f == 0 else 0 # rises/lowers out of the pipe
	# pipe lip at the bottom
	_rect(img, 3, 21, 10, 3, C_DARKGREEN)
	_rect(img, 4, 21, 8, 1, C_BLACK)
	# stem
	_rect(img, 7, 16 + bob, 2, 5 - bob, C_GREEN)
	# head bulb with lips
	_rect(img, 4, 8 + bob, 8, 5, C_RED)
	_rect(img, 5, 6 + bob, 6, 2, C_RED)
	_rect(img, 4, 9 + bob, 1, 3, C_WHITE) # lip highlights
	_rect(img, 11, 9 + bob, 1, 3, C_WHITE)
	# mouth cavity opens on alternating frames (with white teeth)
	if f == 0:
		_rect(img, 6, 9 + bob, 4, 2, C_BLACK)
		_px(img, 6, 9 + bob, C_WHITE)
		_px(img, 9, 10 + bob, C_WHITE)
	else:
		_rect(img, 5, 10 + bob, 6, 1, C_DARKRED) # closed slit

# --- Spiny: red/orange body with a spike crown; curls into a spike ball ----
static func _draw_spiny(img: Image, anim: String, phase: int) -> void:
	if anim == "shell":
		# curled spiky ball
		_rect(img, 5, 6, 6, 6, C_ORANGE)
		for i in range(4):
			_px(img, 4 + i * 2, 4, C_WHITE) # top spikes
			_px(img, 4 + i * 2, 13, C_WHITE) # bottom spikes
		_px(img, 3, 7, C_WHITE)
		_px(img, 12, 9, C_WHITE)
		return
	var f := phase % 2
	# spike crown (zigzag alternates with the shuffle for a crawling look)
	for i in range(5):
		var sy := 3 + ((i + phase) % 2)
		_px(img, 4 + i * 2, sy, C_WHITE)
		_px(img, 4 + i * 2, sy + 1, C_OFFWHITE)
	# body
	_rect(img, 4, 5, 8, 6, C_RED)
	_rect(img, 3, 7, 10, 4, C_ORANGE)
	_eyes(img, 9, 7)
	_rect(img, 3, 9, 2, 1, C_DARKRED) # snout
	# little feet shuffle
	_rect(img, 4 + f, 12, 3, 3, C_GOLD)
	_rect(img, 9 - f, 12, 3, 3, C_GOLD)

# --- Boo: peek-a-boo ghost; hides its face on alternating frames -----------
static func _draw_boo(img: Image, anim: String, phase: int) -> void:
	if anim == "squished":
		_rect(img, 3, 12, 10, 4, C_WHITE)
		_rect(img, 5, 13, 6, 2, C_OFFWHITE)
		return
	var hiding := phase % 2 == 1 # covers face when "looked at"
	# round ghost body with soft edge
	_rect(img, 4, 2, 8, 10, C_WHITE)
	_rect(img, 3, 4, 10, 7, C_WHITE)
	_rect(img, 5, 12, 6, 2, C_OFFWHITE) # wavy bottom hem
	# ears/arms silhouette nubs
	_px(img, 3, 6, C_OFFWHITE)
	_px(img, 12, 8, C_OFFWHITE)
	if hiding:
		# hands over face + sly grin peeking between fingers
		_rect(img, 5, 5, 6, 4, C_OFFWHITE)
		_rect(img, 6, 7, 4, 1, C_BLACK)
		_px(img, 7, 6, C_WHITE)
	else:
		# wide-open grin with fangs + eyes
		_rect(img, 5, 5, 2, 2, C_BLACK)
		_rect(img, 9, 5, 2, 2, C_BLACK)
		_rect(img, 5, 9, 6, 3, C_BLACK)
		_px(img, 6, 9, C_WHITE) # fangs
		_px(img, 9, 9, C_WHITE)

# --- Dry Bones: walking skeleton; legs rattle with each step ---------------
static func _draw_dry_bones(img: Image, anim: String, phase: int) -> void:
	if anim == "squished":
		_rect(img, 4, 20, 8, 4, C_OFFWHITE)
		return
	var f := phase % 2
	# skull with eye sockets
	_rect(img, 5, 2, 6, 5, C_OFFWHITE)
	_px(img, 6, 4, C_BLACK)
	_px(img, 9, 4, C_BLACK)
	_rect(img, 6, 6, 4, 1, C_GRAY) # jaw shadow
	# spine + ribs
	_rect(img, 7, 7, 2, 8, C_OFFWHITE)
	for i in range(3):
		_rect(img, 5, 8 + i * 2, 6, 1, C_OFFWHITE)
	# arms
	_rect(img, 3, 9 + f, 2, 4 - f, C_OFFWHITE)
	_rect(img, 11, 9 - f, 2, 4 + f, C_OFFWHITE)
	# rattling legs (swap forward/back each frame)
	if f == 0:
		_rect(img, 5, 16, 2, 6, C_OFFWHITE)
		_rect(img, 9, 17, 2, 5, C_OFFWHITE)
	else:
		_rect(img, 5, 17, 2, 5, C_OFFWHITE)
		_rect(img, 9, 16, 2, 6, C_OFFWHITE)

# --- Chargin' Chuck: helmeted runner, charges with alternating stride ------
static func _draw_chuck(img: Image, anim: String, phase: int) -> void:
	if anim == "squished":
		_rect(img, 3, 12, 10, 4, Color(0.98, 0.88, 0.55)) # face-down skin blob
		return
	var f := phase % 2
	var lean := -1 if f == 0 else 0 # leans into the charge
	# football helmet + face
	_rect(img, 6, 2 + lean, 6, 4, Color(0.35, 0.30, 0.28))
	_px(img, 5, 3 + lean, C_GRAY) # facemask bar
	_rect(img, 7, 4 + lean, 4, 2, Color(0.98, 0.88, 0.55))
	_px(img, 10, 4 + lean, C_BLACK) # eye
	# jersey torso (striped)
	_rect(img, 5, 8, 7, 4, C_BLUE)
	_rect(img, 5, 9, 7, 1, C_WHITE) # stripe
	_rect(img, 5, 11, 7, 1, C_WHITE)
	# charging arms pumping
	_rect(img, 3, 9 + f, 2, 2, Color(0.98, 0.88, 0.55))
	_rect(img, 12, 8 - lean, 2, 3, Color(0.98, 0.88, 0.55))
	# charging legs (alternating cleats)
	_rect(img, 5 + f * 2, 12, 2, 4, C_WHITE)
	_rect(img, 9 - f, 13, 2, 3, C_WHITE)
	_rect(img, 4 + f * 2, 15, 3, 1, C_BLACK) # cleats

# --- Bullet Bill: lurching black missile with gliding "arms" ---------------
static func _draw_bullet_bill(img: Image, anim: String, phase: int) -> void:
	if anim == "squished":
		_rect(img, 4, 12, 8, 4, C_BLACK)
		return
	var jolt := -1 if phase % 2 == 0 else 1 # hover lurch up/down
	# elongated rounded body
	_rect(img, 4, 3 + jolt, 8, 9, C_BLACK)
	_rect(img, 5, 2 + jolt, 6, 1, C_BLACK)
	_rect(img, 5, 12 + jolt, 6, 1, C_BLACK)
	# angry white eyes + grin (Bill's signature face)
	_rect(img, 6, 5 + jolt, 2, 2, C_WHITE)
	_rect(img, 9, 5 + jolt, 2, 2, C_WHITE)
	_px(img, 7, 5 + jolt, C_BLACK)
	_px(img, 9, 6 + jolt, C_BLACK)
	_rect(img, 6, 9 + jolt, 4, 1, C_WHITE) # grin
	# stubby arms + tail flame flicker
	_rect(img, 2, 7 + jolt, 2, 2, C_BLACK)
	_rect(img, 13, 8 - jolt, 1, 2, Color(0.9, 0.5, 0.1)) # exhaust flicker
	_px(img, 14, 9 - jolt, Color(0.9, 0.8, 0.2))

# ---------------------------------------------------------------------------
# Procedural block rendering
# ---------------------------------------------------------------------------

const QMARK_PATTERN := [
	".####.",
	"##..##",
	"....##",
	"...##.",
	"..##..",
	"......",
	"..##..",
]

static func _render_block_frame(block_type: String, phase: int) -> Image:
	var size: Vector2i = BLOCK_SIZES[block_type]
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(C_TRANSPARENT)
	match block_type:
		"question": _draw_question_block(img, phase)
		"turn_block": _draw_turn_block(img, phase)
		"coin": _draw_coin_block(img, phase)
		"brick": _draw_brick(img)
		"on_off": _draw_on_off_block(img, phase)
	return img

static func _draw_question_block(img: Image, phase: int) -> void:
	var pulse: float = [0.0, 0.35, 1.0, 0.35][phase % 4] # shimmer brightness cycle
	# golden block body with darker rivet corners
	_rect(img, 1, 1, 14, 14, C_GOLD)
	_rect(img, 1, 1, 14, 1, Color(0.98, 0.85, 0.4))
	_rect(img, 2, 3, 1, 1, C_BLACK)
	_rect(img, 13, 3, 1, 1, C_BLACK)
	_rect(img, 2, 12, 1, 1, C_BLACK)
	_rect(img, 13, 12, 1, 1, C_BLACK)
	# '?' glyph — highlight sweeps diagonally across the phase cycle
	var hl := phase % 4
	for yy in range(QMARK_PATTERN.size()):
		var row: String = QMARK_PATTERN[yy]
		for xx in range(row.length()):
			if row[xx] == "#":
				var c := Color(1.0, 0.85, 0.3).lerp(Color(1.0, 1.0, 0.92), pulse) if (xx + yy) % 4 == hl else C_WHITE
				_px(img, 4 + xx, 4 + yy, c)

static func _draw_turn_block(img: Image, phase: int) -> void:
	# silver/white block with a chunky arrow that spins through 4 phases
	_rect(img, 1, 1, 14, 14, C_OFFWHITE)
	_rect(img, 2, 2, 12, 12, C_GRAY)
	_rect(img, 3, 3, 10, 10, C_OFFWHITE)
	# chunky black arrow pointing left/right/up/down per spin phase
	match phase % 4:
		0: _arrow_left(img)
		1: _arrow_right(img)
		2: _arrow_up(img)
		3: _arrow_down(img)

static func _arrow_left(img: Image) -> void:
	_rect(img, 5, 7, 4, 2, C_BLACK) # shaft
	_px(img, 8, 5, C_BLACK)
	_px(img, 8, 9, C_BLACK)
	_px(img, 7, 6, C_BLACK)
	_px(img, 7, 8, C_BLACK)

static func _arrow_right(img: Image) -> void:
	_rect(img, 7, 7, 4, 2, C_BLACK)
	_px(img, 7, 5, C_BLACK)
	_px(img, 7, 9, C_BLACK)
	_px(img, 8, 6, C_BLACK)
	_px(img, 8, 8, C_BLACK)

static func _arrow_up(img: Image) -> void:
	_rect(img, 7, 7, 2, 4, C_BLACK)
	_px(img, 5, 9, C_BLACK)
	_px(img, 9, 9, C_BLACK)
	_px(img, 6, 8, C_BLACK)
	_px(img, 8, 8, C_BLACK)

static func _arrow_down(img: Image) -> void:
	_rect(img, 7, 5, 2, 4, C_BLACK)
	_px(img, 5, 6, C_BLACK)
	_px(img, 9, 6, C_BLACK)
	_px(img, 6, 7, C_BLACK)
	_px(img, 8, 7, C_BLACK)

static func _draw_coin_block(img: Image, phase: int) -> void:
	# spinning coin: width cycles full -> mid -> sliver -> mid (4 frames)
	var widths := [10, 6, 2, 6]
	var w: int = widths[phase % 4]
	var x0 := 8 - w / 2
	_rect(img, x0, 3, w, 10, C_GOLD)
	if w >= 4:
		_rect(img, x0 + w / 2 - 1, 4, 2, 8, C_YELLOW) # inner shine
	if w > 2:
		_px(img, x0, 5, Color(0.7, 0.45, 0.08)) # rim shading

static func _draw_brick(img: Image) -> void:
	# classic SMW brick: running-bond mortar lines on orange-brown body
	_rect(img, 1, 2, 14, 12, C_BROWN)
	var mortar := Color(0.25, 0.14, 0.08)
	for yy in [6, 10]:
		_rect(img, 1, yy, 14, 1, mortar)
	for i in range(3):
		var row_top := 2 + i * 4
		var offs: int = 0 if i % 2 == 0 else 4
		for xx in range(offs, 15, 8):
			_rect(img, xx, row_top + 1, 1, (3 if row_top + 4 <= 14 else 14 - row_top - 1), mortar)
	_rect(img, 1, 2, 14, 1, Color(0.7, 0.45, 0.25)) # top highlight

static func _draw_on_off_block(img: Image, phase: int) -> void:
	var on := phase % 2 == 0 # P-switch style lit/unlit blink
	var body := C_GREEN if on else C_DARKGREEN
	var glyph := Color(1.0, 0.3, 0.5) if on else Color(0.4, 0.2, 0.25)
	_rect(img, 1, 1, 14, 14, body)
	_rect(img, 1, 1, 14, 1, C_WHITE if on else C_GRAY)
	# simple "power" diamond glyph in the center
	_px(img, 8, 6, glyph)
	_rect(img, 7, 7, 3, 1, glyph)
	_px(img, 8, 9, glyph)
	_px(img, 6, 8, glyph)
	_px(img, 10, 8, glyph)

# ---------------------------------------------------------------------------
# Procedural particle textures
# ---------------------------------------------------------------------------

const _PIXEL_TEXTURES := {
	"square": ["####", "####", "####", "####"],
	"puff": [".##.", "####", "####", ".##."],
	"spark": [".#.", "###", ".#."],
	"star": ["..#..", ".###.", "#####", ".###.", "..#.."],
}

static func _pixel_texture(shape: String) -> ImageTexture:
	assert(_PIXEL_TEXTURES.has(shape))
	var rows: Array = _PIXEL_TEXTURES[shape]
	var h := rows.size()
	var w := (rows[0] as String).length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(C_TRANSPARENT)
	for yy in range(h):
		var row: String = rows[yy]
		for xx in range(w):
			if row[xx] == "#":
				img.set_pixel(xx, yy, C_WHITE)
	return ImageTexture.create_from_image(img)