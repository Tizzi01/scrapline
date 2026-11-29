// Scrapline 3D: the SWING RANGE ring under HINGE's feet (scripts/combat/swing_ring.gd).
// A subtle dotted circle: the AREA HINGE can cut without walking. While a line is drawn, a thin
// cobalt arc on the ring shows the INK left (it shrinks from meter_span toward 0). After a swing the
// dots dim and refill around the circle (recovery). `fade` is the overall opacity (settings).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

uniform float radius = 2.6;
uniform float dot_spacing = 0.34;      // metres between dots
uniform float dot_size = 0.04;         // dot radius, metres
uniform float line_w = 0.022;          // ink arc half width, metres
uniform vec4 dot_color : source_color = vec4(1.0, 0.98, 0.94, 0.8);
uniform vec4 meter_color : source_color = vec4(0.2, 0.42, 1.0, 0.95);
uniform float meter = 0.0;             // 0..1 share of the allowed length used
uniform float meter_start = 0.0;       // angle (atan(z, x)) where the stroke started
uniform float meter_dir = 1.0;         // +1 or -1: which way the arc grows
uniform float meter_span = 4.712389;   // allowed length as an angle (0.75 x 2 pi)
uniform float meter_on = 0.0;          // 1 while drawing
uniform float ready = 1.0;             // 0 right after a swing .. 1 ready again
uniform float fade = 1.0;              // overall alpha

varying vec2 lp;

void vertex() {
	lp = VERTEX.xz;
}

void fragment() {
	float d = length(lp);
	float a = atan(lp.y, lp.x);
	float circ = 6.2831853 * radius;
	float n = max(8.0, floor(circ / dot_spacing));
	float cell = 6.2831853 / n;
	// dots: nearest dot centre on the ring
	float k = floor(a / cell + 0.5);
	vec2 c = vec2(cos(k * cell), sin(k * cell)) * radius;
	float dd = length(lp - c);
	float aa = fwidth(dd) * 1.2;
	float dotm = 1.0 - smoothstep(dot_size - aa, dot_size + aa, dd);
	// recovery: dots refill around the ring (from the top of the screen, clockwise)
	float u = fract((k * cell + 1.5707963) / 6.2831853 + 1.0);
	float lit = step(u, ready + 0.0001);
	float dot_a = dot_color.a * mix(0.28, 1.0, lit);
	vec4 col = vec4(dot_color.rgb, dot_a * dotm);
	float arc_k = 0.0;
	// meter arc: angular distance from the start along meter_dir
	if (meter_on > 0.5) {
		float rel = mod((a - meter_start) * meter_dir + 12.566370, 6.2831853);
		float span = meter * meter_span;
		float band = 1.0 - smoothstep(line_w - fwidth(d), line_w + fwidth(d), abs(d - radius));
		float on_arc = step(rel, span) * band;
		col = mix(col, meter_color, on_arc);
		arc_k = on_arc;
	}
	ALBEDO = col.rgb;
	ALPHA = col.a * mix(fade, max(fade, 0.55), arc_k);
}
