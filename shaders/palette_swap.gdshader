// M71 — 16-bit indexed palette-swap shader.
//
// The base player sprite is drawn with a small set of canonical "key" colors:
//   KEY_PRIMARY   = bright red   (hat / shirt)     #F82020
//   KEY_SECONDARY = bright blue  (overalls)        #1050F8
//   KEY_ACCENT    = bright yellow( trim / buttons) #F8D820
// Within a tight RGB distance tolerance each key color is replaced by its
// replacement uniform, while outlines / skin / eyes / shoes stay crisp.
// A star_flash_intensity term adds an optional rainbow tint (invincibility).

shader_type canvas_item;

uniform vec4 primary_color : source_color = vec4(0.973, 0.125, 0.125, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.063, 0.314, 0.973, 1.0);
uniform vec4 accent_color : source_color = vec4(0.973, 0.847, 0.125, 1.0);
uniform float star_flash_intensity : hint_range(0.0, 1.0) = 0.0;

const vec3 KEY_PRIMARY = vec3(0.973, 0.125, 0.125);
const vec3 KEY_SECONDARY = vec3(0.063, 0.314, 0.973);
const vec3 KEY_ACCENT = vec3(0.973, 0.847, 0.125);
const float TOLERANCE = 0.15; // tight threshold — only exact key colors swap

vec3 hue_to_rgb(float h) {
	// Cheap smooth rainbow from a hue wheel [0..1).
	return 0.5 + 0.5 * cos(6.2831853 * (h + vec3(0.0, 0.333, 0.667)));
}

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	vec3 col = src.rgb;

	if (src.a > 0.0) {
		// Indexed palette swap with tight tolerance so outlines/skin stay put.
		float d_primary = distance(col, KEY_PRIMARY);
		float d_secondary = distance(col, KEY_SECONDARY);
		float d_accent = distance(col, KEY_ACCENT);

		if (d_primary < TOLERANCE) {
			col = mix(col, primary_color.rgb, 1.0 - smoothstep(TOLERANCE * 0.6, TOLERANCE, d_primary));
		}
		if (d_secondary < TOLERANCE) {
			col = mix(col, secondary_color.rgb, 1.0 - smoothstep(TOLERANCE * 0.6, TOLERANCE, d_secondary));
		}
		if (d_accent < TOLERANCE) {
			col = mix(col, accent_color.rgb, 1.0 - smoothstep(TOLERANCE * 0.6, TOLERANCE, d_accent));
		}

		// Optional star-flash rainbow tint (animated hue drift).
		if (star_flash_intensity > 0.0) {
			float flash = 0.5 + 0.5 * sin(TIME * 24.0);
			vec3 rainbow = hue_to_rgb(fract(UV.x * 0.5 + TIME * 1.5));
			col = mix(col, col * (rainbow * 1.6), star_flash_intensity * flash);
		}
	}

	COLOR = vec4(col, src.a);
}