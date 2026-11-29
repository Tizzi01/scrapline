class_name StaticBatch
extends RefCounted
# Draw-call saver for web: merges solid props into a few big meshes, one per yard chunk.
# Originals get hidden but stay in the tree with their collision, look stays identical.

const CELL := 9.0   # Metres per chunk side.


# Returns how many props got merged.
static func merge(props: Array, host: Node3D) -> int:
	var buckets := {}   # Vector2i to [ [arrays...] ].
	var hidden: Array[MeshInstance3D] = []

	# Sort every solid shared-material prop into a chunk bucket.
	for jp in props:
		if not (jp is JunkProp):
			continue
		var p := jp as JunkProp
		if p.body == null or not (p.body is StaticBody3D) or p.mesh_instance == null:
			continue
		var mi := p.mesh_instance
		if mi.material_override != Looks.solid() or not mi.visible or mi.mesh == null:
			continue
		var casts := mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var xf := mi.global_transform
		var c := Vector2i(floori(xf.origin.x / CELL), floori(xf.origin.z / CELL))
		var key := [c, casts]
		var k := str(key)
		if not buckets.has(k):
			buckets[k] = {"casts": casts, "parts": []}
		for si in mi.mesh.get_surface_count():
			(buckets[k]["parts"] as Array).append([mi.mesh.surface_get_arrays(si), xf])
		hidden.append(mi)

	# One merged mesh per bucket.
	var made := 0
	for k in buckets:
		var b: Dictionary = buckets[k]
		var m := _combine(b["parts"])
		if m == null:
			continue
		var out := MeshInstance3D.new()
		out.name = "Batch_%d" % made
		out.mesh = m
		out.material_override = Looks.solid()
		if not b["casts"]:
			out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(out)
		made += 1

	# Hide the originals.
	for mi in hidden:
		mi.visible = false
		mi.set_meta("batched", true)
	return hidden.size()


static func _combine(parts: Array) -> ArrayMesh:
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var T := PackedFloat32Array()
	var C := PackedColorArray()
	var I := PackedInt32Array()
	var has_t := true
	var has_c := true

	for part in parts:
		var a: Array = part[0]
		var xf: Transform3D = part[1]
		var nb := xf.basis.inverse().transposed()

		# Verts and normals into world space.
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var base := V.size()
		for p in v:
			V.append(xf * p)
		var n = a[Mesh.ARRAY_NORMAL]
		if n != null:
			for q in (n as PackedVector3Array):
				N.append((nb * q).normalized())
		else:
			for i in v.size():
				N.append(Vector3.UP)

		# Tangents (outline normals).
		var t = a[Mesh.ARRAY_TANGENT]
		if t != null and (t as PackedFloat32Array).size() == v.size() * 4:
			var tt := t as PackedFloat32Array
			for i in v.size():
				# Outline pushes along TANGENT in model space: turn it but keep its length (scale).
				var d := xf.basis * Vector3(tt[i * 4], tt[i * 4 + 1], tt[i * 4 + 2])
				T.append(d.x)
				T.append(d.y)
				T.append(d.z)
				T.append(tt[i * 4 + 3])
		else:
			has_t = false

		# Colours.
		var c = a[Mesh.ARRAY_COLOR]
		if c != null and (c as PackedColorArray).size() == v.size():
			C.append_array(c)
		else:
			has_c = false

		# Indices, offset by where this part starts.
		var idx = a[Mesh.ARRAY_INDEX]
		if idx != null and (idx as PackedInt32Array).size() > 0:
			for k in (idx as PackedInt32Array):
				I.append(k + base)
		else:
			for k in v.size():
				I.append(base + k)

	if V.is_empty():
		return null

	# Build the surface.
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = V
	arr[Mesh.ARRAY_NORMAL] = N
	if has_t:
		arr[Mesh.ARRAY_TANGENT] = T
	if has_c:
		arr[Mesh.ARRAY_COLOR] = C
	arr[Mesh.ARRAY_INDEX] = I
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
