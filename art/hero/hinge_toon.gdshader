// Scrapline hero HINGE: 3-step toon matching the Blender concept renders.
// Set base_color per material from the GLB (body, joint, cloth, paint, chrome, face, steel).
// Glow parts (eyes, blade, blade_core) keep the GLB's emissive StandardMaterial3D instead.
// Put hinge_outline.gdshader in next_pass for the thin outline.
shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform vec4 base_color : source_color = vec4(0.337, 0.384, 0.478, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.141, 0.114, 0.227, 1.0);  // shadows lean violet-navy, never grey
uniform float shadow_mix : hint_range(0.0, 1.0) = 0.35;
uniform float shadow_dark : hint_range(0.0, 1.0) = 0.42;
uniform float lit_step : hint_range(0.0, 1.0) = 0.32;
uniform float hi_step : hint_range(0.0, 1.0) = 0.93;
uniform float hi_amount : hint_range(0.0, 1.0) = 0.28;

void fragment() {
	ALBEDO = vec3(1.0);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	vec3 shadow = mix(base_color.rgb * shadow_dark, shadow_tint.rgb, shadow_mix);
	vec3 hi = mix(base_color.rgb, vec3(1.0), hi_amount);
	vec3 c = ndl < lit_step ? shadow : (ndl < hi_step ? base_color.rgb : hi);
	DIFFUSE_LIGHT += c * LIGHT_COLOR / PI;
}
