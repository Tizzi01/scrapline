// Scrapline 3D: the impact flash at a cut (scripts/combat/slasher.gd). A camera-facing quad with a
// white core, a cobalt rim and four short spikes, drawn additive. No texture (one tiny shader).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 rim : source_color = vec4(0.45, 0.62, 1.0, 1.0);
uniform float fade = 1.0;

void vertex() {
	// face the camera (billboard)
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float spikes = pow(abs(cos(a * 2.0)), 24.0) * (1.0 - smoothstep(0.2, 1.0, r));
	float disc = 1.0 - smoothstep(0.0, 0.55, r);
	vec3 c = mix(rim.rgb, core.rgb, disc) * (disc + spikes * 0.8);
	ALBEDO = c * fade;
	ALPHA = 1.0;
}
