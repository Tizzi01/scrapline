// Scrapline 3D oil puddle: glossy dark oil, a thin rainbow sheen just inside the edge, a clean wet
// rim, and one stylised glint sliver (the sky reflection drawn as a shape, no real reflections).
// Mesh: props/scripts/oil_puddle.gd. UV.x = 0 centre .. 1 oil edge .. >1 wet rim; UV.y = angle 0..1;
// UV2 = position in the puddle (radius 1); COLOR.g = 1 on the main puddle (drops get no glint).
// Values come from themes/junkyard.tres (Oil puddles) through scripts/core/looks.gd.
shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform vec3 oil_core : source_color = vec3(0.045, 0.04, 0.05);
uniform vec3 oil_edge : source_color = vec3(0.10, 0.085, 0.09);
uniform vec3 oil_rim : source_color = vec3(0.22, 0.155, 0.11);
uniform float sheen = 0.55;
uniform float sheen_width = 0.26;
uniform vec3 glint : source_color = vec3(0.86, 0.84, 0.80);
uniform float glint_strength = 0.85;
uniform vec2 glint_dir = vec2(-0.55, -0.83);   // world x / z direction of the glint from the centre

varying vec2 qw;

void vertex() {
	qw = (MODEL_MATRIX * vec4(UV2.x, 0.0, UV2.y, 0.0)).xz;
}

vec3 hue(float h) {
	return clamp(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

void fragment() {
	float r = UV.x;
	float aa = max(fwidth(r), 0.002);
	vec3 c = mix(oil_core, oil_edge, smoothstep(0.15, 0.95, r));
	// rainbow sheen: a thin band just inside the edge, hue shifting along it
	float s0 = 1.0 - sheen_width;
	float band = smoothstep(s0, s0 + sheen_width * 0.55, r) * (1.0 - smoothstep(0.94 - aa, 0.985, r));
	float h = r * 2.6 + UV.y * 2.0 + sin(UV.y * 6.2832 * 3.0) * 0.06;
	c += hue(h) * band * sheen * 0.16;
	// glint: a crescent following the puddle's own shape on the sky side, plus one dot
	if (COLOR.g > 0.5) {
		vec2 d = normalize(qw + vec2(1e-5));
		float cosang = dot(d, normalize(glint_dir));
		float t = clamp((cosang - 0.72) / 0.28, 0.0, 1.0);           // 0 at the ends of the arc, 1 in the middle
		float half_w = 0.07 * sqrt(t);
		float arc = 1.0 - smoothstep(half_w - aa, half_w + aa, abs(r - 0.66));
		arc *= step(0.001, t);
		vec2 dot_at = normalize(glint_dir) * 0.40 + vec2(-normalize(glint_dir).y, normalize(glint_dir).x) * 0.30;
		float dd = length(qw - dot_at);
		float dot_m = 1.0 - smoothstep(0.075 - aa * 2.0, 0.075 + aa * 2.0, dd);
		c = mix(c, glint, max(arc, dot_m) * glint_strength);
	}
	// the wet rim outside the oil, with a crisp edge both sides
	float rim = smoothstep(1.0 - aa, 1.0 + aa, r);
	c = mix(c, oil_rim, rim);
	ALBEDO = c;
	ROUGHNESS = 0.2;
}
