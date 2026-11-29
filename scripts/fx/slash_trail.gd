class_name SlashTrail
extends MeshInstance3D
## The blade trail: a ribbon between the hilt and the tip of the blade over the last `trail_time`.
## Seconds, HINGE's cobalt accent fading out behind the blade, with a bright inner edge at the tip.
## Fed by Slasher (add_sample each physics frame while the blade moves). One draw call.

var life := 0.13                       ## Seconds a sample lives (settings.trail_time).
var hilts := PackedVector3Array()      ## Per sample: blade start, tip, age (s).
var tips := PackedVector3Array()
var ages := PackedFloat32Array()
var samples: Array:                    ## (tests) one entry per live sample.
	get:
		return Array(ages)
var am := ArrayMesh.new()          ## Rebuilt each frame while the trail lives (an ImmediateMesh did not draw on WebGL).
var _v := PackedVector3Array()
var _c := PackedColorArray()
var _n := PackedVector3Array()
var _has_mesh := false
var _arr := []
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
	hilts.append(hilt)
	tips.append(tip)
	ages.append(0.0)


func clear() -> void:
	hilts.clear()
	tips.clear()
	ages.clear()
	if _has_mesh:
		am.clear_surfaces()
		_has_mesh = false


## Ages are game time (delta is scaled): the trail freezes in a hit-stop and lingers in slow-mo.
## Nothing is allocated per frame except the mesh upload while the trail is alive.
func _process(delta: float) -> void:
	if ages.is_empty():
		return
	var drop := 0
	for i in ages.size():
		ages[i] += delta
		if ages[i] >= life:
			drop = i + 1
	if drop > 0:
		hilts = hilts.slice(drop)
		tips = tips.slice(drop)
		ages = ages.slice(drop)
	if _has_mesh:
		am.clear_surfaces()
		_has_mesh = false
	if ages.size() < 2:
		return
	var th := JunkTheme.get_default()
	_v.clear()
	_c.clear()
	for i in ages.size() - 1:
		var ka := 1.0 - clampf(ages[i] / life, 0.0, 1.0)
		var kb := 1.0 - clampf(ages[i + 1] / life, 0.0, 1.0)
		var h0 := hilts[i]
		var t0 := tips[i]
		var h1 := hilts[i + 1]
		var t1 := tips[i + 1]
		# Inner ribbon (cobalt, fading toward the hilt) and a bright edge near the tip.
		var m0 := h0.lerp(t0, 0.8)
		var m1 := h1.lerp(t1, 0.8)
		var ca := Color(th.slash_trail, 0.0)
		_quad(h0, m0, m1, h1, ca, Color(th.slash_trail, 0.9 * pow(ka, 1.3)), Color(th.slash_trail, 0.9 * pow(kb, 1.3)), ca)
		_quad(m0, t0, t1, m1, Color(th.slash_core, ka), Color(th.slash_core, 0.6 * ka), Color(th.slash_core, 0.6 * kb), Color(th.slash_core, kb))
	if _n.size() != _v.size():
		_n.resize(_v.size())
		_n.fill(Vector3.UP)
	if _arr.is_empty():
		_arr.resize(Mesh.ARRAY_MAX)
	_arr[Mesh.ARRAY_VERTEX] = _v
	_arr[Mesh.ARRAY_NORMAL] = _n
	_arr[Mesh.ARRAY_COLOR] = _c
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arr)
	_has_mesh = true


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	_v.append(a); _c.append(ca)
	_v.append(b); _c.append(cb)
	_v.append(c); _c.append(cc)
	_v.append(a); _c.append(ca)
	_v.append(c); _c.append(cc)
	_v.append(d); _c.append(cd)
