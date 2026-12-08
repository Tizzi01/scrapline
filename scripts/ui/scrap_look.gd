extends RefCounted
class_name ScrapLook
# ui bits that look welded out of scrap

const PLATE := """
shader_type canvas_item;
uniform vec4 base : source_color = vec4(0.46, 0.42, 0.38, 1.0);
uniform vec4 rust : source_color = vec4(0.6, 0.29, 0.15, 1.0);
uniform float plates = 4.0;
uniform float seed = 1.0;
uniform float press = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5);
}

void fragment() {
	vec2 g = vec2(plates, 2.0);
	vec2 cell = floor(UV * g);
	vec2 f = fract(UV * g);
	float h = hash(cell);
	vec3 col = mix(base.rgb, rust.rgb, smoothstep(0.5, 0.9, h)) * (0.85 + 0.3 * hash(cell + 7.0));
	float seam = smoothstep(0.0, 0.07, f.x) * smoothstep(0.0, 0.07, f.y) * smoothstep(0.0, 0.07, 1.0 - f.x) * smoothstep(0.0, 0.07, 1.0 - f.y);
	col *= mix(0.3, 1.0, seam);
	col += (1.0 - f.y) * 0.1 - f.x * 0.04;
	float riv = smoothstep(0.05, 0.025, length(abs(f - 0.5) - vec2(0.36, 0.3)));
	col = mix(col, col * 1.6 + 0.12, riv);
	col *= 0.9 + 0.2 * hash(floor(UV * vec2(40.0, 12.0)));
	vec2 e = abs(UV - 0.5) * 2.0;
	float chip = 0.03 * hash(floor(UV * 24.0));
	float alpha = 1.0 - smoothstep(0.95, 1.0, max(e.x, e.y) + chip);
	float bev = smoothstep(0.0, 0.16, min(min(UV.x, UV.y), min(1.0 - UV.x, 1.0 - UV.y)));
	col *= mix(0.4, 1.08, bev);
	col += (1.0 - bev) * (0.5 - UV.y) * 0.5;
	col += smoothstep(0.4, 0.0, UV.y) * 0.07;
	vec2 sc = abs(UV - 0.5);
	float bolt = smoothstep(0.05, 0.034, length(sc - vec2(0.45, 0.33)));
	col = mix(col, vec3(0.1, 0.09, 0.08), bolt);
	col *= 1.0 - press * 0.35;
	COLOR = vec4(col, alpha);
}
"""

static var _shader: Shader


static func plate(c: Control, seed := 1.0, plates := 4.0, tint := Color(0.46, 0.42, 0.38)) -> ColorRect:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = PLATE
	var r := ColorRect.new()
	r.name = "Plate"
	r.show_behind_parent = true
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("seed", seed)
	m.set_shader_parameter("plates", plates)
	m.set_shader_parameter("base", tint)
	r.material = m
	c.add_child(r)
	return r


static func button(b: Button, seed := 1.0, plates := 4.0, tint := Color(0.46, 0.42, 0.38)) -> void:
	var m := plate(b, seed, plates, tint).material as ShaderMaterial
	var sb := StyleBoxEmpty.new()
	sb.set_content_margin_all(18)
	for k in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, sb)
	b.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.04))
	b.add_theme_constant_override("outline_size", 8)
	b.button_down.connect(func() -> void: m.set_shader_parameter("press", 1.0))
	b.button_up.connect(func() -> void: m.set_shader_parameter("press", 0.0))
