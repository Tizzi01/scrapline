class_name Looks
extends RefCounted
## The few shared materials the whole chapter uses (so draw calls stay low), and the OUTLINE ON / OFF.
## Switch. OUTLINE ON = toon shading and an inverted-hull black outline (a second pass that pushes the.
## Mesh out along its smoothed normals and draws only its back faces). OUTLINE OFF = soft 3D shading.

static var _solid: StandardMaterial3D      ## Every prop, the robot body.
static var _oil: StandardMaterial3D        ## Puddles (glossy black).
static var _ground: StandardMaterial3D     ## Ground and decals (never outlined).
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


static func oil() -> StandardMaterial3D:
	if _oil == null:
		_oil = StandardMaterial3D.new()
		_oil.vertex_color_use_as_albedo = true
		_oil.vertex_color_is_srgb = true
		_oil.roughness = 0.14
		_oil.metallic_specular = 0.9
	return _oil


static func ground() -> StandardMaterial3D:
	if _ground == null:
		_ground = StandardMaterial3D.new()
		_ground.vertex_color_use_as_albedo = true
		_ground.vertex_color_is_srgb = true
		_ground.roughness = 1.0
		_ground.metallic_specular = 0.1
		_apply(_ground, false)
	return _ground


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
	_apply(ground(), false)


static func reset_from_theme() -> void:
	var th := JunkTheme.get_default()
	outline_on = th.outline_enabled
	set_outline_width(th.outline_width)
	set_outline(outline_on)
