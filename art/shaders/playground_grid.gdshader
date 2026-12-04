shader_type spatial;
// the playground floor as a wide tiled grid: thin lines every metre, a heavier one every five
// the lines are measured in world space so the floor can be any size and still line up with the arena
render_mode cull_disabled;

uniform vec4 base : source_color = vec4(0.93, 0.93, 0.92, 1.0);
uniform vec4 line : source_color = vec4(0.58, 0.61, 0.66, 1.0);
uniform float cell = 1.0;
uniform float big_every = 5.0;
uniform float width = 0.025;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid_line(vec2 p, float w) {
	vec2 f = abs(fract(p - 0.5) - 0.5);
	vec2 fw = fwidth(p);
	vec2 l = vec2(1.0) - smoothstep(vec2(w), vec2(w) + fw, f);
	return max(l.x, l.y);
}

void fragment() {
	float small = grid_line(wpos.xz / cell, width);
	float big = grid_line(wpos.xz / (cell * big_every), width * 0.6);
	vec3 col = mix(base.rgb, line.rgb, small * 0.55);
	col = mix(col, line.rgb * 0.85, big);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
