// M76 — Optional CRT scanline / vignette / phosphor-glow overlay.
//
// A full-screen canvas_item shader applied to a ColorRect inside a
// CanvasLayer above the game world. When `enabled == false` it is a clean
// passthrough so the overlay costs nothing visually (and can be hidden).
// All effects are deliberately subtle: retro scanlines, soft vignette,
// gentle barrel curvature and a faint phosphor bloom — no harsh distortion.

shader_type canvas_item;

uniform bool enabled = true;
uniform float scanline_intensity : hint_range(0.0, 1.0) = 0.25;
uniform float scanline_count = 270.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.18;
uniform float curvature : hint_range(0.0, 0.15) = 0.03;

void fragment() {
	// Clean passthrough when the effect is toggled off.
	if (!enabled) {
		COLOR = texture(TEXTURE, UV);
	} else {
		// Subtle barrel curvature (sample-space warp around screen center).
		vec2 uv = UV;
		if (curvature > 0.0) {
			vec2 centered = uv * 2.0 - vec2(1.0);
			float r2 = dot(centered, centered);
			uv += centered * r2 * curvature;
		}

		// Black bars outside the warped frame (letterbox stays clean).
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			COLOR = vec4(0.0, 0.0, 0.0, texture(TEXTURE, UV).a);
		} else {
			vec4 src = texture(TEXTURE, uv);

			// Phosphor glow: faint soft bloom lifted from a blurred mip sample.
			vec3 glow = textureLod(TEXTURE, uv, 1.5).rgb * 0.12;

			// Retro scanlines: darken alternate raster lines with a sine raster.
			float raster = 0.5 + 0.5 * sin(uv.y * scanline_count * TAU);
			float attenuation = 1.0 - scanline_intensity * raster;

			// Vignette: smooth darkening toward the screen corners.
			vec2 to_center = uv - vec2(0.5);
			float vign = 1.0 - vignette_strength * dot(to_center, to_center) * 4.0;

			vec3 col = src.rgb * attenuation * clamp(vign, 0.0, 1.0) + glow * src.a;

			COLOR = vec4(col, src.a);
		}
	}
}