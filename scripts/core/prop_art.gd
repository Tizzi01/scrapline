class_name PropArt
extends RefCounted
## The modelled props (res://art/props/*.glb, built in Blender by tools/blender/build_props.py).
## The GLBs carry no colours, only a palette SLOT, a rust mask, a painted shade and an edge light per.
## Corner (in UV and UV2). add() pours those triangles into a MeshKit with colours from the theme, so:
## - every prop is still ONE mesh with the shared vertex-colour material (one draw call),
## - the theme colours, the prop's rust amount and its tint still work.

enum { MAIN, MAIN_DARK, RUST, RUST_DARK, RUST_LIGHT, STEEL, STEEL_DARK, RUBBER, GLASS, WOOD, WOOD_DARK,
	OIL, CONCRETE, PAINT2, DIRT, SHEEN }
const SLOT_COUNT := 16
const DIR := "res://art/props/"

## File to { part name to { "p": PackedVector3Array, "n": PackedVector3Array (per triangle),.
## "slot": PackedInt32Array, "rust": PackedFloat32Array, "shade": PackedFloat32Array, "hl": PackedFloat32Array,.
## "aabb": AABB } } (all per corner, triangle list).
static var _cache := {}


static func parts(file: String) -> Dictionary:
	if _cache.has(file):
		return _cache[file]
	var out := {}
	var ps := load(DIR + file + ".glb") as PackedScene
	if ps == null:
		push_error("PropArt: missing " + DIR + file + ".glb")
		_cache[file] = out
		return out
	var root := ps.instantiate()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			out[String(n.name)] = _read((n as MeshInstance3D).mesh)
	root.free()
	_cache[file] = out
	return out


static func has_part(file: String, part: String) -> bool:
	return parts(file).has(part)


static func part(file: String, part_name: String) -> Dictionary:
	var d: Dictionary = parts(file)
	if not d.has(part_name):
		push_error("PropArt: %s has no part %s (has %s)" % [file, part_name, d.keys()])
		return {}
	return d[part_name]


static func tri_count(file: String, part_name: String) -> int:
	var d := part(file, part_name)
	return 0 if d.is_empty() else (d["p"] as PackedVector3Array).size() / 3


static func _read(m: Mesh) -> Dictionary:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var slot := PackedInt32Array()
	var rust := PackedFloat32Array()
	var shade := PackedFloat32Array()
	var hl := PackedFloat32Array()
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var count := idx.size() if not idx.is_empty() else v.size()
		for k in count:
			var i := idx[k] if not idx.is_empty() else k
			p.append(v[i])
			if k % 3 == 0:
				n.append(nn[i])
			slot.append(clampi(int(floor(uv[i].x * SLOT_COUNT)), 0, SLOT_COUNT - 1))
			rust.append(clampf(uv[i].y, 0.0, 1.0))
			shade.append(uv2[i].x * 2.0)
			hl.append(clampf(uv2[i].y, 0.0, 1.0))
	var box := AABB()
	if not p.is_empty():
		box = AABB(p[0], Vector3.ZERO)
		for q in p:
			box = box.expand(q)
	return {"p": p, "n": n, "slot": slot, "rust": rust, "shade": shade, "hl": hl, "aabb": box}


## The 16 slot colours for a prop. `main` already carries the prop's tint.
static func palette(th: JunkTheme, main: Color, paint2: Color) -> PackedColorArray:
	var c := PackedColorArray()
	c.resize(SLOT_COUNT)
	c[MAIN] = main
	c[MAIN_DARK] = main.darkened(0.22)
	c[RUST] = th.rust
	c[RUST_DARK] = th.rust_dark
	c[RUST_LIGHT] = th.rust_light
	c[STEEL] = th.steel
	c[STEEL_DARK] = th.steel_dark
	c[RUBBER] = th.rubber
	c[GLASS] = th.glass_dark
	c[WOOD] = th.wood
	c[WOOD_DARK] = th.wood_dark
	c[OIL] = th.oil
	c[CONCRETE] = th.concrete
	c[PAINT2] = paint2
	c[DIRT] = th.dirt_dark
	c[SHEEN] = th.oil.lerp(th.rust_dark, 0.35)
	return c


## Pour a part into `kit`, placed with `xf`. rust_amt = the prop's rust (0..1): spots the model marks as.
## Rusty turn toward the theme rust colours. edge_light = how much the light edges show.
static func add(kit: MeshKit, file: String, part_name: String, xf: Transform3D, cols: PackedColorArray,
		rust_amt: float, th: JunkTheme, edge_light := 1.0) -> void:
	var d := part(file, part_name)
	if d.is_empty():
		return
	var p: PackedVector3Array = d["p"]
	var nrm: PackedVector3Array = d["n"]
	var slot: PackedInt32Array = d["slot"]
	var rust: PackedFloat32Array = d["rust"]
	var shade: PackedFloat32Array = d["shade"]
	var hl: PackedFloat32Array = d["hl"]
	var nb := xf.basis.inverse().transposed()
	var rk := clampf(rust_amt, 0.0, 1.0) * 1.7
	var cc: Array[Color] = [Color(), Color(), Color()]
	for t in range(0, p.size(), 3):
		for k in 3:
			var i := t + k
			var c: Color = cols[slot[i]]
			var r := rust[i] * rk
			if r > 0.0:
				var rc := th.rust_light.lerp(th.rust, smoothstep(0.0, 0.5, r)).lerp(th.rust_dark, smoothstep(0.55, 1.4, r))
				c = c.lerp(rc, clampf(r * 1.1, 0.0, 1.0))
			var s := shade[i]
			c = Color(c.r * s, c.g * s, c.b * s)
			var h := hl[i] * edge_light
			if h > 0.0:
				c = c.lerp(c.lightened(0.45), clampf(h, 0.0, 1.0))
			cc[k] = c
		kit.tri_cols(xf * p[t], xf * p[t + 1], xf * p[t + 2], cc[0], cc[1], cc[2], nb * nrm[t / 3])


## Box collision around a part (after xf), shrunk a little so the outline sits just outside it.
static func aabb_of(file: String, part_name: String, xf := Transform3D()) -> AABB:
	var d := part(file, part_name)
	if d.is_empty():
		return AABB()
	return xf * (d["aabb"] as AABB)
