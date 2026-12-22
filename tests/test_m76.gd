extends SceneTree

## M76 — Integer Pixel Scaling & Optional CRT Filter. Verifies:
##   - compute_integer_scale returns exact factors for common desktop sizes
##   - compute_viewport_rect centers cleanly with clean letterboxing
##   - crt_scanlines.gdshader loads, overlay toggles visibility + uniforms
##   - save/load display settings round-trips (temp file deleted after)

const TestDisplayScaler := preload("res://scripts/art/display_scaler.gd")
const SETTINGS_PATH := "user://test_m76_display.json"

var _ran: bool = false
var _frames: int = 0
var _ok: bool = true

func _initialize() -> void:
	pass

# Frame-2 runner: let autoloads settle before exercising the display scaler.
func _physics_process(_delta: float) -> bool:
	if _ran:
		if _ok:
			print("PASS: M76")
			quit(0)
		else:
			push_error("M76 FAILED")
			quit(1)
		return false
	_frames += 1
	if _frames < 2:
		return false
	_ran = true

	# --- Integer scale factors -----------------------------------------
	_check(TestDisplayScaler.compute_integer_scale(Vector2i(1920, 1080)) == 4, "scale @1920x1080 == 4")
	_check(TestDisplayScaler.compute_integer_scale(Vector2i(1280, 720)) == 2, "scale @1280x720 == 2")
	_check(TestDisplayScaler.compute_integer_scale(Vector2i(2560, 1440)) == 5, "scale @2560x1440 == 5")
	_check(TestDisplayScaler.compute_integer_scale(Vector2i(3840, 2160)) == 8, "scale @3840x2160 == 8")
	_check(TestDisplayScaler.compute_integer_scale(Vector2i(320, 200)) == 1, "scale @320x200 == 1")

	# --- Centered viewport rects ---------------------------------------
	var rect_hd: Rect2i = TestDisplayScaler.compute_viewport_rect(Vector2i(1920, 1080))
	_check(rect_hd == Rect2i(0, 0, 1920, 1080), "1920x1080 -> full-bleed rect")
	var rect_720: Rect2i = TestDisplayScaler.compute_viewport_rect(Vector2i(1280, 720))
	_check(rect_720 == Rect2i(160, 90, 960, 540), "1280x720 -> letterboxed 960x540 centered rect")

	# --- Shader loads cleanly ------------------------------------------
	var shader_res: Shader = load("res://shaders/crt_scanlines.gdshader")
	_check(shader_res != null, "crt_scanlines.gdshader loads")
	if shader_res == null:
		return false

	# --- CRT overlay creation / toggle / uniforms ----------------------
	var overlay := TestDisplayScaler.create_crt_overlay(false, 0.25)
	root.add_child(overlay)
	_check(overlay.name == "CRTOverlay", "overlay named CRTOverlay")
	_check(not overlay.visible, "overlay starts hidden when disabled")

	var rect_node: ColorRect = overlay.get_node_or_null("CRTRect") as ColorRect
	_check(rect_node != null, "overlay contains CRTRect")
	if rect_node == null:
		return false
	_check(rect_node.mouse_filter == Control.MOUSE_FILTER_IGNORE, "CRTRect ignores mouse")

	var mat := rect_node.material as ShaderMaterial
	_check(mat != null and mat.shader == shader_res, "CRTRect uses crt_scanlines material")
	_check(mat.get_shader_parameter("enabled") == false, "shader starts disabled")

	TestDisplayScaler.set_crt_enabled(overlay, true)
	_check(overlay.visible, "set_crt_enabled(true) shows overlay")
	_check(mat.get_shader_parameter("enabled") == true, "set_crt_enabled sets enabled uniform")

	TestDisplayScaler.set_crt_params(overlay, 0.6, 0.35)
	_check(is_equal_approx(float(mat.get_shader_parameter("scanline_intensity")), 0.6), "scanline_intensity updated")
	_check(is_equal_approx(float(mat.get_shader_parameter("vignette_strength")), 0.35), "vignette_strength updated")

	TestDisplayScaler.set_crt_enabled(overlay, false)
	_check(not overlay.visible and mat.get_shader_parameter("enabled") == false, "set_crt_enabled(false) hides + passthrough")

	overlay.free()

	# --- Settings round-trip -------------------------------------------
	var settings := {
		"scale_mode": "integer",
		"crt_enabled": true,
		"scanline_intensity": 0.3,
	}
	_check(TestDisplayScaler.save_display_settings(settings, SETTINGS_PATH), "save_display_settings writes file")
	var loaded: Dictionary = TestDisplayScaler.load_display_settings(SETTINGS_PATH)
	_check(loaded == settings, "load_display_settings round-trips exactly")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	_check(not FileAccess.file_exists(SETTINGS_PATH), "temp settings file deleted")

	return false

func _check(cond: bool, label: String) -> void:
	if not cond:
		_ok = false
		push_error("M76 check failed: " + label)