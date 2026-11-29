class_name MeshKit
extends RefCounted
# Builds ONE flat-shaded vertex-colour mesh out of many simple parts (one draw call per prop).
# Face jitter, fake ground AO, optional rust from below, smoothed normals in TANGENT for the outline.

static var _wind := 0

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var rng: RandomNumberGenerator
var face_jitter := 0.05
var ao_h := 0.9          # Height (m) where the ground darkening fades out.
var ao_min := 0.62       # Brightness right at the ground.
var use_low := false     # Blend toward low_col near the ground (rust rising from the dirt).
var low_col := Color.BLACK
var low_h := 0.4
var outline_mult := 1.0  # Per-prop outline mult (JunkProp.outline_scale).
var auto_outline := true # Small props get thinner lines.


func _init(r: RandomNumberGenerator = null, th: JunkTheme = null) -> void:
	rng = r if r != null else RandomNumberGenerator.new()
	if th != null:
		face_jitter = th.face_jitter
		ao_min = 1.0 - th.ao_strength
	if _wind == 0:
		_calibrate()


# Godot's front-face winding, measured from a built-in mesh so we never guess it.
static func _calibrate() -> void:
	var a := BoxMesh.new().get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var p0 := v[idx[0]]
	var p1 := v[idx[1]]
	var p2 := v[idx[2]]
	_wind = 1 if (p1 - p0).cross(p2 - p0).dot(n[idx[0]]) > 0.0 else -1


func _shade(c: Color, y: float) -> Color:
	var o := c
	if use_low and low_h > 0.0:
		o = low_col.lerp(c, smoothstep(0.0, low_h, y))  # Rust from the ground up.
	var k := lerpf(ao_min, 1.0, smoothstep(0.0, ao_h, y)) if ao_h > 0.0 else 1.0  # Fake AO.
	return Color(o.r * k, o.g * k, o.b * k, 1.0)


# One triangle, outward only needs to point roughly away from the solid.
func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, outward: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-14:
		return

	# Flip to godot's winding if needed.
	var s := 1 if n.dot(outward) > 0.0 else -1
	if s != _wind:
		var t := b
		b = c
		c = t
		n = -n

	# Flat normal and one jitter for the whole face.
	var nn := n.normalized() * float(_wind)
	var f := 1.0 + rng.randf_range(-face_jitter, face_jitter)
	for p in [a, b, c]:
		var pv: Vector3 = p
		verts.append(pv)
		norms.append(nn)
		var sc := _shade(col, pv.y)
		cols.append(Color(sc.r * f, sc.g * f, sc.b * f, 1.0))


# One triangle with a colour per corner (modelled props), same jitter / AO / rust rules.
func tri_cols(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, outward: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-14:
		return

	# Flip winding, corner colours swap along.
	var s := 1 if n.dot(outward) > 0.0 else -1
	if s != _wind:
		var t := b
		b = c
		c = t
		var tc := cb
		cb = cc
		cc = tc
		n = -n

	var nn := n.normalized() * float(_wind)
	var f := 1.0 + rng.randf_range(-face_jitter, face_jitter)
	var pts := [a, b, c]
	var cs := [ca, cb, cc]
	for k in 3:
		var pv: Vector3 = pts[k]
		verts.append(pv)
		norms.append(nn)
		var sc := _shade(cs[k], pv.y)
		cols.append(Color(sc.r * f, sc.g * f, sc.b * f, 1.0))


# Outline factor from mesh size: ~0.6x at 1 m, 1x at 2.5 m, max 1.25x.
static func size_outline_factor(longest: float) -> float:
	return clampf(sqrt(maxf(longest, 0.01) / 2.5), 0.6, 1.25)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, outward: Vector3) -> void:
	tri(a, b, c, col, outward)
	tri(a, c, d, col, outward)


# Any Godot primitive placed with a transform, crush > 0 dents it (shared corners move together).
func prim(m: PrimitiveMesh, xf: Transform3D, col: Color, crush := 0.0) -> void:
	var arr := m.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var nb := xf.basis.inverse().transposed()

	# Place and crush the verts, one dent per shared corner so the shape stays closed.
	var p := PackedVector3Array()
	p.resize(v.size())
	var cache := {}
	for i in v.size():
		var q := xf * v[i]
		if crush > 0.0:
			var key := Vector3i(roundi(v[i].x * 1000.0), roundi(v[i].y * 1000.0),
					roundi(v[i].z * 1000.0))
			if not cache.has(key):
				cache[key] = Vector3(rng.randf_range(-crush, crush),
						-absf(rng.randf_range(-crush, crush)) * 0.7,
						rng.randf_range(-crush, crush))
			var off: Vector3 = cache[key]
			q += off
		p[i] = q

	# Triangles (indexed or not).
	if idx.is_empty():
		for t in range(0, v.size() - 2, 3):
			tri(p[t], p[t + 1], p[t + 2], col, nb * (n[t] + n[t + 1] + n[t + 2]))
	else:
		for t in range(0, idx.size() - 2, 3):
			var i0 := idx[t]
			var i1 := idx[t + 1]
			var i2 := idx[t + 2]
			tri(p[i0], p[i1], p[i2], col, nb * (n[i0] + n[i1] + n[i2]))


func box(size: Vector3, xf: Transform3D, col: Color, crush := 0.0) -> void:
	var b := BoxMesh.new()
	b.size = size
	prim(b, xf, col, crush)


func cyl(r_bottom: float, r_top: float, h: float, segs: int, xf: Transform3D, col: Color,
		crush := 0.0) -> void:
	var c := CylinderMesh.new()
	c.bottom_radius = r_bottom
	c.top_radius = r_top
	c.height = h
	c.radial_segments = segs
	c.rings = 0
	prim(c, xf, col, crush)


# Box with a smaller / shifted top (car bodies, cabins, slabs), no bottom face.
func frustum(xf: Transform3D, bot: Vector2, top: Vector2, h: float, off: Vector2, col: Color,
		crush := 0.0) -> void:
	var pts := [
		Vector3(-bot.x, 0, -bot.y), Vector3(bot.x, 0, -bot.y),
		Vector3(bot.x, 0, bot.y), Vector3(-bot.x, 0, bot.y),
		Vector3(-top.x + off.x, h, -top.y + off.y), Vector3(top.x + off.x, h, -top.y + off.y),
		Vector3(top.x + off.x, h, top.y + off.y), Vector3(-top.x + off.x, h, top.y + off.y)]

	# Crush (top corners can only sink) and place.
	for i in 8:
		var q: Vector3 = pts[i]
		if crush > 0.0:
			q += Vector3(rng.randf_range(-crush, crush),
					(rng.randf_range(-crush, 0.0) if i >= 4 else 0.0),
					rng.randf_range(-crush, crush))
		pts[i] = xf * q

	# Centre, so each face knows which way is out.
	var ctr := Vector3.ZERO
	for q in pts:
		ctr += q
	ctr /= 8.0

	# Top and 4 sides.
	var faces := [[4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
	for f in faces:
		var a: Vector3 = pts[f[0]]
		var b: Vector3 = pts[f[1]]
		var c: Vector3 = pts[f[2]]
		var d: Vector3 = pts[f[3]]
		quad(a, b, c, d, col, (a + b + c + d) * 0.25 - ctr)


# Flat irregular disc facing up (puddles, stains), one radius per spoke.
func disc(center: Vector3, radii: PackedFloat32Array, col: Color, rot := 0.0) -> void:
	var n := radii.size()
	var keep := face_jitter
	face_jitter = 0.0  # No jitter on flat discs.
	for i in n:
		var a0 := rot + TAU * float(i) / n
		var a1 := rot + TAU * float(i + 1) / n
		var p0 := center + Vector3(cos(a0), 0, sin(a0)) * radii[i]
		var p1 := center + Vector3(cos(a1), 0, sin(a1)) * radii[(i + 1) % n]
		tri(center, p0, p1, col, Vector3.UP)
	face_jitter = keep


func is_empty() -> bool:
	return verts.is_empty()


func commit() -> ArrayMesh:
	var m := ArrayMesh.new()
	if verts.is_empty():
		return m

	# Smoothed normals (per position) for the outline shell, stored in TANGENT.
	var sum := {}
	for i in verts.size():
		var key := Vector3i(roundi(verts[i].x * 500.0), roundi(verts[i].y * 500.0),
				roundi(verts[i].z * 500.0))
		var prev: Vector3 = sum.get(key, Vector3.ZERO)
		sum[key] = prev + norms[i]

	# Outline width mult in the colour alpha (Looks outline shader: width * alpha * 2).
	var mult := outline_mult
	if auto_outline:
		var box := AABB(verts[0], Vector3.ZERO)
		for v in verts:
			box = box.expand(v)
		mult *= size_outline_factor(maxf(box.size.x, maxf(box.size.y, box.size.z)))
	var alpha := clampf(mult * 0.5, 0.0, 1.0)
	for i in cols.size():
		cols[i].a = alpha

	# Pack the tangents.
	var tan := PackedFloat32Array()
	tan.resize(verts.size() * 4)
	for i in verts.size():
		var key := Vector3i(roundi(verts[i].x * 500.0), roundi(verts[i].y * 500.0),
				roundi(verts[i].z * 500.0))
		var s: Vector3 = sum[key]
		s = s.normalized() if s.length_squared() > 1e-8 else norms[i]
		tan[i * 4] = s.x
		tan[i * 4 + 1] = s.y
		tan[i * 4 + 2] = s.z
		tan[i * 4 + 3] = 1.0

	# Build the surface.
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TANGENT] = tan
	arr[Mesh.ARRAY_COLOR] = cols
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func xf(pos: Vector3, rot_deg := Vector3.ZERO) -> Transform3D:
	var b := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y),
			deg_to_rad(rot_deg.z)))
	return Transform3D(b, pos)
