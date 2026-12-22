// M72 — SMW iconic circular Iris-Out / Iris-In warp transition.
//
// progress 0.0 = fully open (nothing covered), 1.0 = fully closed
// (whole screen filled with fill_color). The iris circle shrinks toward
// center_uv with aspect-corrected distance so it stays round on a
// 640x360 viewport stretched to widescreen displays.

shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec2 center_uv = vec2(0.5, 0.5);
uniform float aspect_ratio = 1.7777;
uniform vec4 fill_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);

void fragment() {
	vec2 offset = UV - center_uv;
	offset.x *= aspect_ratio; // keep the circle round regardless of viewport shape
	float dist = length(offset);

	// Radius of the inscribed rect corner in aspect space: at progress=1.0
	// the fill covers every pixel, even screen corners.
	float max_radius = length(vec2(0.5 * aspect_ratio, 0.5));
	float radius = max_radius * (1.0 - progress);

	// Anti-aliased edge (a couple of pixels of feather at most).
	float aa = max(fwidth(dist), 0.002);
	float inside = smoothstep(radius + aa, radius - aa, dist);

	COLOR = fill_color * (1.0 - inside);
}