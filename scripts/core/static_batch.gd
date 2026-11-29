class_name StaticBatch
extends RefCounted
## Draw-call saver for the web: after the chapter is built, the meshes of every SOLID (not pushable).
## Prop that uses the shared prop material are copied into a few big meshes, one per area of the.
## Yard (so off-screen areas are still culled), and the originals are hidden (they stay in the tree.
## With their collision, so nothing else changes). Each prop costs 3 draw calls (colour, outline.
## Pass, shadow); a merged chunk costs the same 3 for all the props in it.
## Vertex colours (palette, rust, outline width in alpha) and the outline's smoothed normals.
## (TANGENT) are carried over, so the look is identical. OUTLINE ON / OFF still works: the chunks use.
## Looks.solid() like the props did.

const CELL := 9.0   ## Metres per chunk side.


## Returns the number of props merged.
static func merge(root: Node3D, host: Node3D) -> int:
	var buckets := {}   # Vector2i to [ [arrays...] ].
	var hidden: Array[MeshInstance3D] = []
	var shadow_off := {}  # Cell to true if any member does not cast (kept separate).
	for jp in root.get_children():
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
		var t = a[Mesh.ARRAY_TANGENT]
		if t != null and (t as PackedFloat32Array).size() == v.size() * 4:
			var tt := t as PackedFloat32Array
			for i in v.size():
				# The outline pushes along TANGENT in model space: keep its length (scale) and turn it.
				var d := xf.basis * Vector3(tt[i * 4], tt[i * 4 + 1], tt[i * 4 + 2])
				T.append(d.x)
				T.append(d.y)
				T.append(d.z)
				T.append(tt[i * 4 + 3])
		else:
			has_t = false
		var c = a[Mesh.ARRAY_COLOR]
		if c != null and (c as PackedColorArray).size() == v.size():
			C.append_array(c)
		else:
			has_c = false
		var idx = a[Mesh.ARRAY_INDEX]
		if idx != null and (idx as PackedInt32Array).size() > 0:
			for k in (idx as PackedInt32Array):
				I.append(k + base)
		else:
			for k in v.size():
				I.append(base + k)
	if V.is_empty():
		return null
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
