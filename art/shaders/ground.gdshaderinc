// Scrapline 3D ground: the vertex colour (ground tones, stains, tracks, the dark frame outside the
// fence) times crisp world-space shapes: damp patches, compacted dirt and gravel pebbles.
// Every value is a uniform set from themes/junkyard.tres by scripts/core/looks.gd.
// Included by ground_toon.gdshader (OUTLINE ON) and ground_soft.gdshader (OUTLINE OFF).

uniform vec3 damp_tint = vec3(0.80, 0.76, 0.74);
uniform float damp_amount = 0.3;
uniform float damp_scale = 7.5;
uniform vec3 compact_tint = vec3(1.09, 1.06, 1.02);
uniform float compact_amount = 0.26;
uniform float compact_scale = 5.5;
uniform float patch_edge = 0.025;
uniform vec3 gravel_dark_tint = vec3(0.60, 0.56, 0.54);
uniform vec3 gravel_light_tint = vec3(1.30, 1.24, 1.16);
uniform float gravel_density = 0.32;
uniform float gravel_cell = 0.34;
uniform float gravel_size = 0.042;
uniform float gravel_light_share = 0.35;
uniform vec2 shadow_offset = vec2(0.018, 0.022);  // pebble shadow, away from the sun (metres)

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float g_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float g_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(g_hash(i), g_hash(i + vec2(1.0, 0.0)), u.x),
		mix(g_hash(i + vec2(0.0, 1.0)), g_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// two octaves and a little warp: blob shapes, never a fine blotchy grain
float g_shape(vec2 p) {
	vec2 w = vec2(g_noise(p * 0.7 + 3.1), g_noise(p * 0.7 + 9.7)) - 0.5;
	p += w * 0.8;
	return g_noise(p) * 0.68 + g_noise(p * 2.1 + 5.3) * 0.32;
}

// crisp mask with an anti-aliased edge
float g_cut(float v, float t, float soft) {
	float aa = max(fwidth(v), 0.0005);
	return smoothstep(t - soft - aa, t + soft + aa, v);
}

vec3 ground_colour(vec3 base) {
	vec2 p = wpos.xz;
	// damp patches (darker), threshold from the coverage amount
	float dv = g_shape(p / max(damp_scale, 0.1));
	float damp = g_cut(dv, mix(0.80, 0.30, clamp(damp_amount, 0.0, 1.0)), patch_edge);
	// compacted dirt (lighter), never on top of damp
	float cv = g_shape(p / max(compact_scale, 0.1) + 41.0);
	float comp = g_cut(cv, mix(0.80, 0.30, clamp(compact_amount, 0.0, 1.0)), patch_edge) * (1.0 - damp);
	vec3 c = base;
	c *= mix(vec3(1.0), damp_tint, damp);
	c *= mix(vec3(1.0), compact_tint, comp);
	// gravel: one pebble per cell at most (kept inside its cell, so no neighbour lookups)
	vec2 cell = floor(p / gravel_cell);
	vec2 f = fract(p / gravel_cell);
	float h = g_hash(cell + 0.37);
	float h2 = g_hash(cell + 19.1);
	float h3 = g_hash(cell + 71.7);
	float dens = gravel_density * (1.0 - comp * 0.75) * (1.0 - damp * 0.3);
	if (h < dens) {
		vec2 at = vec2(0.25) + vec2(h2, h3) * 0.5;
		float r = gravel_size / gravel_cell * (0.6 + 0.8 * h2);
		vec2 d = (f - at) * vec2(1.0, 0.75 + h3 * 0.5);
		float dist = length(d);
		float aa = max(fwidth(dist), 0.0005);
		float peb = 1.0 - smoothstep(r - aa, r + aa, dist);
		if (h3 < gravel_light_share) {
			float sd = length(d - shadow_offset / gravel_cell);
			float sh = (1.0 - smoothstep(r - aa, r + aa, sd)) * (1.0 - peb);
			c *= mix(vec3(1.0), gravel_dark_tint, sh * 0.8);
			c *= mix(vec3(1.0), gravel_light_tint, peb);
		} else {
			c *= mix(vec3(1.0), gravel_dark_tint, peb);
		}
	}
	return c;
}

#ifndef GROUND_ROUGH
#define GROUND_ROUGH 1.0
#endif

// the vertex colours and tints are sRGB values (like the theme), lighting is linear
vec3 g_to_linear(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void fragment() {
	ALBEDO = g_to_linear(ground_colour(COLOR.rgb));
	ROUGHNESS = GROUND_ROUGH;
	SPECULAR = 0.1;
}
