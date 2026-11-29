class_name StrokeLine
extends MeshInstance3D
## The dashed preview of the line being drawn (art/shaders/stroke_line.gdshader), on the ground,.
## Following Hinge (the stroke is stored as offsets from him). The mesh is rebuilt only when the.
## Line grows; dashes, the passed part and the fade are shader uniforms (no per-frame rebuild).

const WIDTH := 0.075
var am := ArrayMesh.new()
var mat: ShaderMaterial
var shown_pts := 0
var _fade := 0.0
var _fade_v := 0.0
static var _shader: Shader


static func shader() -> Shader:
	if _shader == null:
		_shader = load("res://art/shaders/stroke_line.gdshader")
	return _shader


func _ready() -> void:
	top_level = true
	mesh = am
	custom_aabb = AABB(Vector3(-8, -1, -8), Vector3(16, 2, 16))
	mat = ShaderMaterial.new()
	mat.shader = shader()
	mat.render_priority = 2
	mat.set_shader_parameter("color", JunkTheme.get_default().slash_trail.lightened(0.25))
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func follow(hero: Vector3) -> void:
	global_position = Vector3(hero.x, 0.03, hero.z)


## Rebuild from the stroke (call when it grew).
func set_stroke(st: SwingStroke) -> void:
	am.clear_surfaces()
	shown_pts = st.size()
	visible = true
	_fade = 1.0
	_fade_v = 0.0
	mat.set_shader_parameter("alpha", 0.85)
	mat.set_shader_parameter("cut_s", -1.0)
	mat.set_shader_parameter("ink", st.ink)
	var n := st.size()
	if n < 2:
		return
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	v.resize(n * 2)
	uv.resize(n * 2)
	idx.resize((n - 1) * 6)
	for i in n:
		var a := st.pts[maxi(0, i - 1)]
		var b := st.pts[mini(n - 1, i + 1)]
		var t := (b - a)
		t = t.normalized() if t.length() > 1e-5 else Vector3.RIGHT
		var side := Vector3(-t.z, 0.0, t.x) * WIDTH * 0.5
		v[i * 2] = st.pts[i] - side
		v[i * 2 + 1] = st.pts[i] + side
		uv[i * 2] = Vector2(st.cum[i], 0.0)
		uv[i * 2 + 1] = Vector2(st.cum[i], 1.0)
	for i in n - 1:
		var k := i * 6
		idx[k] = i * 2
		idx[k + 1] = i * 2 + 1
		idx[k + 2] = i * 2 + 2
		idx[k + 3] = i * 2 + 1
		idx[k + 4] = i * 2 + 3
		idx[k + 5] = i * 2 + 2
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


## The blade has passed `s` metres along the line: hide the part behind it.
func set_cut(s: float) -> void:
	mat.set_shader_parameter("cut_s", s)


## Fade the line out over `seconds` (after the swing).
func fade_out(seconds: float) -> void:
	_fade_v = 1.0 / maxf(seconds, 0.01)


func clear() -> void:
	am.clear_surfaces()
	shown_pts = 0
	visible = false
	_fade_v = 0.0


func _process(delta: float) -> void:
	if _fade_v <= 0.0 or not visible:
		return
	_fade = maxf(0.0, _fade - delta * _fade_v)
	mat.set_shader_parameter("alpha", 0.85 * _fade)
	if _fade <= 0.0:
		clear()
