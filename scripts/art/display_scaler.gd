# M76 — Integer pixel scaling controller & CRT overlay helper.
#
# Computes exact integer scale factors from the SNES-era base resolution
# (480x270) to any desktop window size, centers the scaled viewport for
# clean letterboxing, and manages an optional toggleable CRT scanline /
# vignette / phosphor-glow overlay driven by shaders/crt_scanlines.gdshader.

extends RefCounted

const BASE_RESOLUTION: Vector2i = Vector2i(480, 270)
const CRT_SHADER_PATH := "res://shaders/crt_scanlines.gdshader"
const SETTINGS_PATH := "user://display_settings.json"

## Maximum integer scale factor that fits `base_res` inside `window_size`.
static func compute_integer_scale(window_size: Vector2i, base_res: Vector2i = BASE_RESOLUTION) -> int:
	var scale_x: int = window_size.x / base_res.x
	var scale_y: int = window_size.y / base_res.y
	return maxi(1, mini(scale_x, scale_y))

## Centered integer-scaled Rect2i (exact multiples of `base_res`) inside the window.
static func compute_viewport_rect(window_size: Vector2i, base_res: Vector2i = BASE_RESOLUTION) -> Rect2i:
	var s: int = compute_integer_scale(window_size, base_res)
	var scaled_size := Vector2i(base_res.x * s, base_res.y * s)
	var pos := Vector2i((window_size.x - scaled_size.x) / 2, (window_size.y - scaled_size.y) / 2)
	return Rect2i(pos, scaled_size)

## Full-rect ColorRect with the CRT shader inside a 'CRTOverlay' CanvasLayer.
static func create_crt_overlay(enabled: bool = false, scanline_intensity: float = 0.25) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "CRTOverlay"
	layer.layer = 100

	var rect := ColorRect.new()
	rect.name = "CRTRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.offset_left = 0.0
	rect.offset_top = 0.0
	rect.offset_right = 0.0
	rect.offset_bottom = 0.0
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var mat := ShaderMaterial.new()
	mat.shader = load(CRT_SHADER_PATH)
	if mat.shader == null:
		return layer
	mat.set_shader_parameter("enabled", enabled)
	mat.set_shader_parameter("scanline_intensity", scanline_intensity)
	rect.material = mat

	layer.add_child(rect)
	layer.visible = enabled
	return layer

## Toggles overlay visibility AND the shader's `enabled` uniform together.
static func set_crt_enabled(overlay: CanvasLayer, enabled: bool) -> void:
	if overlay == null:
		return
	overlay.visible = enabled
	var mat := _get_crt_material(overlay)
	if mat != null:
		mat.set_shader_parameter("enabled", enabled)

## Updates the CRT shader's scanline_intensity / vignette_strength uniforms.
static func set_crt_params(overlay: CanvasLayer, scanline_intensity: float, vignette_strength: float = 0.18) -> void:
	var mat := _get_crt_material(overlay)
	if mat == null:
		return
	mat.set_shader_parameter("scanline_intensity", clampf(scanline_intensity, 0.0, 1.0))
	mat.set_shader_parameter("vignette_strength", clampf(vignette_strength, 0.0, 1.0))

## Persists display settings as JSON; returns true on a clean write.
static func save_display_settings(settings: Dictionary, path: String = SETTINGS_PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(settings))
	file.close()
	return true

## Loads persisted display settings; returns {} when missing or corrupt.
static func load_display_settings(path: String = SETTINGS_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		return parsed
	return {}

static func _get_crt_material(overlay: CanvasLayer) -> ShaderMaterial:
	if overlay == null:
		return null
	for child in overlay.get_children():
		var rect := child as ColorRect
		if rect != null and rect.material is ShaderMaterial:
			return rect.material
	return null