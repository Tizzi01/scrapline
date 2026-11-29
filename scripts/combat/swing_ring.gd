class_name SwingRing
extends MeshInstance3D
## The dotted SWING RANGE circle on the ground under Hinge (art/shaders/swing_ring.gdshader).
## Slasher keeps it under the player and sets the stroke meter (cobalt arc filling up along the.
## Ring while drawing) and the recovery refill (dots dim, then light up again around the ring).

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
	mat.shader = shader()
	mat.render_priority = 1
	var th := JunkTheme.get_default()
	mat.set_shader_parameter("meter_color", Color(th.slash_trail, 0.95))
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


func follow(p: Vector3) -> void:
	global_position = Vector3(p.x, 0.022, p.z)


## Used = 0..1 share of the allowed stroke, start = angle where it began (atan2(z, x)), dir = +1 / -1.
func set_meter(on: bool, used: float, start: float, dir: float, span: float) -> void:
	mat.set_shader_parameter("meter_on", 1.0 if on else 0.0)
	mat.set_shader_parameter("meter", clampf(used, 0.0, 1.0))
	mat.set_shader_parameter("meter_start", start)
	mat.set_shader_parameter("meter_dir", dir)
	mat.set_shader_parameter("meter_span", span)


func set_ready(r: float) -> void:
	mat.set_shader_parameter("ready", clampf(r, 0.0, 1.0))


func meter() -> float:
	return float(mat.get_shader_parameter("meter"))
