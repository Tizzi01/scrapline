shader_type spatial;
render_mode unshaded;
// rubber belt with ribs that slide along it, uv.y runs along the belt

uniform vec4 belt : source_color = vec4(0.09, 0.08, 0.08, 1.0);
uniform vec4 rib : source_color = vec4(0.22, 0.2, 0.18, 1.0);
uniform vec4 edge : source_color = vec4(0.85, 0.55, 0.12, 1.0);
uniform float speed = 1.5;         // same as the belt's push, so it looks right
uniform float length_m = 6.0;      // belt length, keeps the ribs a fixed size
uniform float rib_gap = 0.35;
uniform float edge_width = 0.06;   // hazard stripe along both sides, 0..0.5 of the width


void fragment() {
	// ribs move with the belt
	float along = UV.y * length_m - TIME * speed;
	float r = step(0.7, fract(along / rib_gap));
	vec3 col = mix(belt.rgb, rib.rgb, r);

	// warning stripes on the sides, slanted so they read as hazard tape
	float side = min(UV.x, 1.0 - UV.x);
	float tape = step(0.5, fract((UV.x + UV.y * length_m) * 2.5));
	if (side < edge_width) {
		col = mix(vec3(0.05), edge.rgb, tape);
	}

	ALBEDO = col;
}
