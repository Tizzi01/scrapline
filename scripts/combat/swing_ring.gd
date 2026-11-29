class_name SwingRing
extends MeshInstance3D
## The dotted SWING RANGE circle on the ground under Hinge (art/shaders/swing_ring.gdshader): the.
## AREA he can cut without walking. Subtle (settings ring_alpha, about 30%), a part brighter while a.
## Line is drawn (ring_alpha_draw). Slasher keeps it under the player and sets the INK meter (a thin.
## Arc that shrinks as the ink is used) and the recovery refill (dots dim, then light up again).

var radius := 2.6
var mat: ShaderMaterial
static var _shader: Shader


static func shader() -> Shader:
	if _shader == null:
		_shader = load("res://art/shaders/swing_ring.gdshader")
	return _shader


func _ready() -> void:
	top_level = true
	mat = ShaderMaterial.new()
	mat.set_shader_parameter("fade", _alpha)
	mat.shader = shader()
	mat.render_priority = 1
	var th := JunkTheme.get_default()
	mat.set_shader_parameter("meter_color", Color(th.slash_trail.lightened(0.2), 0.8))
	mat.set_shader_parameter("dot_color", Color(1.0, 0.98, 0.94, 1.0))
	set_alpha(0.3)
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_radius(radius)


func set_radius(r: float) -> void:
	radius = r
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * (r * 2.0 + 0.6)
	mesh = pm
	if mat != null:
		mat.set_shader_parameter("radius", r)


## The ring shader's angle for a flat offset (atan2(z, x)).
static func angle_of(v: Vector3) -> float:
	return atan2(v.z, v.x)


func follow(p: Vector3) -> void:
	global_position = Vector3(p.x, 0.022, p.z)


## Used = 0..1 share of the allowed stroke, start = angle where it began (atan2(z, x)), dir = +1 / -1.
func set_meter(on: bool, used: float, start: float, dir: float, span: float) -> void:
	mat.set_shader_parameter("meter_on", 1.0 if on else 0.0)
	mat.set_shader_parameter("meter", clampf(used, 0.0, 1.0))
	mat.set_shader_parameter("meter_start", start)
	mat.set_shader_parameter("meter_dir", dir)
	mat.set_shader_parameter("meter_span", span)


## Overall opacity (0..1). Smoothly approached, so it never pops.
func set_alpha(a: float) -> void:
	_alpha_want = clampf(a, 0.0, 1.0)


var _alpha_want := 0.3
var _alpha := 0.3


func _process(delta: float) -> void:
	if absf(_alpha - _alpha_want) > 0.002:
		_alpha = lerpf(_alpha, _alpha_want, 1.0 - exp(-12.0 * delta))
		mat.set_shader_parameter("fade", _alpha)


func alpha() -> float:
	return _alpha_want


func set_ready(r: float) -> void:
	mat.set_shader_parameter("ready", clampf(r, 0.0, 1.0))


func meter() -> float:
	return float(mat.get_shader_parameter("meter"))
