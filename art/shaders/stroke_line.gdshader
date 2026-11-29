// Scrapline 3D: the dashed PREVIEW line of a drawn swing (scripts/combat/stroke_line.gd).
// UV.x = metres along the line. Dashes, a soft edge, the part the blade already passed hidden
// (cut_s), and the line gets fainter toward the end of the ink (a quiet ink meter).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

uniform vec4 color : source_color = vec4(0.35, 0.55, 1.0, 1.0);
uniform float alpha = 0.85;
uniform float dash = 0.16;          // dash length (m)
uniform float gap = 0.09;           // gap length (m)
uniform float cut_s = -1.0;         // the blade has passed this far (m): hide what is behind it
uniform float ink = 12.0;           // the stroke's ink (m)

void fragment() {
	float s = UV.x;
	float period = dash + gap;
	float ph = mod(s, period);
	float aa = fwidth(s) * 1.5;
	float on = smoothstep(0.0, aa, ph) * (1.0 - smoothstep(dash - aa, dash, ph));
	float edge = 1.0 - smoothstep(0.55, 1.0, abs(UV.y * 2.0 - 1.0));
	float passed = smoothstep(cut_s - 0.05, cut_s + 0.15, s);
	float fade = mix(1.0, 0.45, clamp(s / max(ink, 0.01), 0.0, 1.0));
	ALBEDO = color.rgb;
	ALPHA = alpha * on * edge * passed * fade;
}
