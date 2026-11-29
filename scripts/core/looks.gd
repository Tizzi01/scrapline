class_name Looks
extends RefCounted
## The few shared materials the whole chapter uses (so draw calls stay low), and the OUTLINE ON / OFF.
## Switch. OUTLINE ON = toon shading and an inverted-hull black outline (a second pass that pushes the.
## Mesh out along its smoothed normals and draws only its back faces). OUTLINE OFF = soft 3D shading.

static var _solid: StandardMaterial3D      ## Every prop, the robot body.
static var _oil: ShaderMaterial            ## Puddles: art/shaders/oil.gdshader (glossy dark oil, sheen, glint).
static var _ground: ShaderMaterial         ## Ground, pad and decals: art/shaders/ground_*.gdshader (never outlined).
static var _accent: StandardMaterial3D     ## The one stranger colour (visor, lamp glow).
static var _lamp: StandardMaterial3D
static var _outline: ShaderMaterial
static var outline_on := true

const OUTLINE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;
uniform vec4 outline_color : source_color = vec4(0.06, 0.045, 0.045, 1.0);
uniform float width = 0.03;
// per-prop width multiplier lives in the vertex colour ALPHA (MeshKit writes multiplier / 2, so
// alpha 0.5 = 1x, 1.0 = 2x). The solid material is opaque, so the alpha is never seen as colour.
void vertex() {
	VERTEX += TANGENT * width * COLOR.a * 2.0;
}
void fragment() {
	ALBEDO = outline_color.rgb;
}
"""


static func outline_mat() -> ShaderMaterial:
	if _outline == null:
		var sh := Shader.new()
		sh.code = OUTLINE_SHADER
		_outline = ShaderMaterial.new()
		_outline.shader = sh
		var th := JunkTheme.get_default()
		_outline.set_shader_parameter("outline_color", th.outline_color)
		_outline.set_shader_parameter("width", th.outline_width)
	return _outline


static func solid() -> StandardMaterial3D:
	if _solid == null:
		_solid = StandardMaterial3D.new()
		_solid.vertex_color_use_as_albedo = true
		_solid.vertex_color_is_srgb = true
		_solid.roughness = 0.9
		_solid.metallic_specular = 0.2
		_apply(_solid, true)
	return _solid


static func oil() -> ShaderMaterial:
	if _oil == null:
		_oil = ShaderMaterial.new()
		_oil.shader = load("res://art/shaders/oil.gdshader")
		apply_oil_theme(JunkTheme.get_default())
	return _oil


static func apply_oil_theme(th: JunkTheme) -> void:
	var m := oil()
	m.set_shader_parameter("oil_core", th.oil_core)
	m.set_shader_parameter("oil_edge", th.oil_edge)
	m.set_shader_parameter("oil_rim", th.oil_rim)
	m.set_shader_parameter("sheen", th.oil_sheen)
	m.set_shader_parameter("sheen_width", th.oil_sheen_width)
	m.set_shader_parameter("glint", th.oil_glint)
	m.set_shader_parameter("glint_strength", th.oil_glint_strength)
	# The glint sits on the sky side, toward the sun.
	var az := deg_to_rad(th.sun_azimuth)
	m.set_shader_parameter("glint_dir", Vector2(sin(az), -cos(az)))


static func ground() -> ShaderMaterial:
	if _ground == null:
		_ground = ShaderMaterial.new()
		_apply_ground()
		apply_ground_theme(JunkTheme.get_default())
	return _ground


## The ground shader's crisp patches and gravel, from the theme (Ground group).
static func apply_ground_theme(th: JunkTheme) -> void:
	var m := ground()
	m.set_shader_parameter("variation", th.ground_variation)
	m.set_shader_parameter("sweep", th.sweep)
	m.set_shader_parameter("sweep_scale", th.ground_variation_scale)
	m.set_shader_parameter("damp_tint", Vector3(th.damp_tint.r, th.damp_tint.g, th.damp_tint.b))
	m.set_shader_parameter("damp_amount", th.damp_amount)
	m.set_shader_parameter("damp_scale", th.damp_scale)
	m.set_shader_parameter("compact_tint", Vector3(th.compact_tint.r, th.compact_tint.g, th.compact_tint.b))
	m.set_shader_parameter("compact_amount", th.compact_amount)
	m.set_shader_parameter("compact_scale", th.compact_scale)
	m.set_shader_parameter("patch_edge", th.patch_edge)
	m.set_shader_parameter("gravel_dark_tint", Vector3(th.gravel_dark_tint.r, th.gravel_dark_tint.g, th.gravel_dark_tint.b))
	m.set_shader_parameter("gravel_light_tint", Vector3(th.gravel_light_tint.r, th.gravel_light_tint.g, th.gravel_light_tint.b))
	m.set_shader_parameter("gravel_density", th.gravel_density)
	m.set_shader_parameter("gravel_cell", th.gravel_cell)
	m.set_shader_parameter("gravel_size", th.gravel_size)
	m.set_shader_parameter("gravel_light_share", th.gravel_light_share)
	# Pebble shadows fall away from the sun.
	var az := deg_to_rad(th.sun_azimuth)
	var away := -Vector2(sin(az), -cos(az)) * 0.026 / tan(deg_to_rad(clampf(th.sun_elevation, 20.0, 89.0))) * 1.6
	m.set_shader_parameter("shadow_offset", away)


static func _apply_ground() -> void:
	var path := "res://art/shaders/ground_toon.gdshader" if outline_on else "res://art/shaders/ground_soft.gdshader"
	_ground.shader = load(path)


static func accent() -> StandardMaterial3D:
	if _accent == null:
		var th := JunkTheme.get_default()
		_accent = StandardMaterial3D.new()
		_accent.albedo_color = th.accent
		_accent.emission_enabled = true
		_accent.emission = th.accent
		_accent.emission_energy_multiplier = 0.9
		_accent.roughness = 0.4
		_apply(_accent, true)
	return _accent


static func lamp() -> StandardMaterial3D:
	if _lamp == null:
		var th := JunkTheme.get_default()
		_lamp = StandardMaterial3D.new()
		_lamp.albedo_color = th.lamp
		_lamp.emission_enabled = true
		_lamp.emission = th.lamp
		_lamp.emission_energy_multiplier = 1.1
		_lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _lamp


static func _apply(m: StandardMaterial3D, outlined: bool) -> void:
	if not m.has_meta("soft_roughness"):
		m.set_meta("soft_roughness", m.roughness)
	if outline_on:
		# Toon: the light/shadow step on a face is sharp when roughness is low.
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.roughness = 0.25
	else:
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		m.roughness = m.get_meta("soft_roughness")
	if outlined:
		m.next_pass = outline_mat() if outline_on else null


## Outline thickness in metres (theme outline_width). The debug panel slider changes it live.
static func outline_width() -> float:
	return float(outline_mat().get_shader_parameter("width"))


static func set_outline_width(w: float) -> void:
	outline_mat().set_shader_parameter("width", maxf(0.0, w))


## Flip the whole chapter between the two looks (debug panel OUTLINE ON / OFF).
static func set_outline(on: bool) -> void:
	outline_on = on
	_apply(solid(), true)
	_apply(accent(), true)
	ground()
	_apply_ground()


static func reset_from_theme() -> void:
	var th := JunkTheme.get_default()
	outline_on = th.outline_enabled
	set_outline_width(th.outline_width)
	set_outline(outline_on)
	apply_ground_theme(th)
	apply_oil_theme(th)


## GROUND VAR slider (CAMERA panel): the one ground variation knob, live.
static func set_ground_variation(v: float) -> void:
	JunkTheme.get_default().ground_variation = maxf(0.0, v)
	ground().set_shader_parameter("variation", maxf(0.0, v))


static func ground_variation() -> float:
	return float(ground().get_shader_parameter("variation"))
