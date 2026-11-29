class_name SlashTrail
extends MeshInstance3D
## The blade trail: a ribbon between the hilt and the tip of the blade over the last `trail_time`.
## Seconds, HINGE's cobalt accent fading out behind the blade, with a bright inner edge at the tip.
## Fed by Slasher (add_sample each physics frame while the blade moves). One draw call.

var life := 0.13                       ## Seconds a sample lives (settings.trail_time).
var samples: Array = []                ## [hilt: Vector3, tip: Vector3, born_usec: int].
var am := ArrayMesh.new()          ## Rebuilt each frame (an ImmediateMesh did not draw on WebGL).
var _v := PackedVector3Array()
var _c := PackedColorArray()
static var _mat: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.no_depth_test = false
		_mat.render_priority = 2
	return _mat


func _ready() -> void:
	top_level = true
	mesh = am
	# The mesh is rebuilt every frame: a fixed big box keeps it from being culled with a stale AABB.
	custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 20, 120))
	material_override = material()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	global_transform = Transform3D.IDENTITY


func add_sample(hilt: Vector3, tip: Vector3) -> void:
	samples.append([hilt, tip, 0.0])


func clear() -> void:
	samples.clear()
	am.clear_surfaces()


## Ages are game time (delta is scaled): the trail freezes in a hit-stop and lingers in slow-mo.
func _process(delta: float) -> void:
	var keep: Array = []
	for s in samples:
		s[2] = float(s[2]) + delta
		if float(s[2]) < life:
			keep.append(s)
	samples = keep
	am.clear_surfaces()
	if samples.size() < 2:
		return
	var th := JunkTheme.get_default()
	_v.clear()
	_c.clear()
	for i in samples.size() - 1:
		var a: Array = samples[i]
		var b: Array = samples[i + 1]
		var ka := 1.0 - clampf(float(a[2]) / life, 0.0, 1.0)
		var kb := 1.0 - clampf(float(b[2]) / life, 0.0, 1.0)
		var h0: Vector3 = a[0]
		var t0: Vector3 = a[1]
		var h1: Vector3 = b[0]
		var t1: Vector3 = b[1]
		# Inner ribbon (cobalt, fading toward the hilt) and a bright edge near the tip.
		var m0 := h0.lerp(t0, 0.8)
		var m1 := h1.lerp(t1, 0.8)
		var ca := Color(th.slash_trail, 0.0)
		_quad(h0, m0, m1, h1, ca, Color(th.slash_trail, 0.9 * pow(ka, 1.3)), Color(th.slash_trail, 0.9 * pow(kb, 1.3)), ca)
		_quad(m0, t0, t1, m1, Color(th.slash_core, ka), Color(th.slash_core, 0.6 * ka), Color(th.slash_core, 0.6 * kb), Color(th.slash_core, kb))
	if _v.is_empty():
		return
	var n := PackedVector3Array()
	n.resize(_v.size())
	n.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = _c
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	for v in [[a, ca], [b, cb], [c, cc], [a, ca], [c, cc], [d, cd]]:
		_c.append(v[1])
		_v.append(v[0])
