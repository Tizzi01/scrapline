// Scrapline hero HINGE: thin inverted-hull outline for Godot 4.
// Use as the next_pass of each hero material (or as a second surface material override).
// outline_px is the line width in SCREEN pixels, so it stays thin and crisp at any zoom.
// Default 1.5 px at 1080p. Tune it per device in the inspector.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;

uniform float outline_px : hint_range(0.0, 8.0, 0.1) = 1.5;
uniform vec4 outline_color : source_color = vec4(0.03, 0.028, 0.04, 1.0);

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n_view = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 n_clip = normalize((PROJECTION_MATRIX * vec4(n_view, 0.0)).xy);
	// push the vertex outward in screen space by outline_px pixels
	clip.xy += n_clip * outline_px * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
