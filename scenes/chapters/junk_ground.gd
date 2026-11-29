@tool
class_name JunkGround
extends Node3D

# The yard floor: dirt with stains and tyre tracks, dark frame past the fence, concrete pad.
# Meshes are made from these knobs, oil puddles and decals are normal child nodes.

@export var margin := 16.0:  ## Ground drawn past the fence (m).
	set(v):
		margin = v
		_editor_rebuild()

@export var cell := 0.5:  ## Ground grid size. smaller = finer dirt shapes, more triangles.
	set(v):
		cell = maxf(v, 0.2)
		_editor_rebuild()

@export var pad_rect := Rect2(-9.6, -12.9, 8.2, 5.4):  ## Cracked concrete pad (x, z, width, depth).
	set(v):
		pad_rect = v
		_editor_rebuild()

## Tyre track centre line (x, z points), from the gate in.
@export var tracks := PackedVector2Array([
	Vector2(0, 16), Vector2(0.3, 12), Vector2(1.2, 8), Vector2(2.8, 4.5), Vector2(4.8, 1.8), Vector2(6.0, 0.0)
]):
	set(v):
		tracks = v
		_editor_rebuild()

@export var track_gauge := 1.6:  ## Distance between the two tyre lines (m).
	set(v):
		track_gauge = v
		_editor_rebuild()

@export var rebuild_now := false:  ## Tick it after moving props so the stains under them follow.
	set(v):
		if v:
			_editor_rebuild()


func _ready() -> void:
	# In the game the chapter builds it during the loading screen.
	if Engine.is_editor_hint():
		build(_chapter_props())


func _editor_rebuild() -> void:
	if Engine.is_editor_hint() and is_inside_tree():
		build(_chapter_props())


func _chapter() -> JunkyardChapter:
	var n := get_parent()
	while n != null:
		if n is JunkyardChapter:
			return n as JunkyardChapter
		n = n.get_parent()
	return null


func _chapter_props() -> Array:
	var ch := _chapter()
	return ch.junk_props() if ch != null else []


func _theme() -> JunkTheme:
	var ch := _chapter()
	return ch.theme_res() if ch != null else JunkTheme.get_default()


func _arena() -> Vector2:
	var ch := _chapter()
	return ch.arena_size if ch != null else Vector2(22, 26)


# ---- build

func build(props: Array) -> void:
	# Old generated meshes out.
	for c in get_children():
		if c.has_meta("generated"):
			remove_child(c)
			c.queue_free()

	var th := _theme()
	_dirt(th, _stains(props))
	_far(th)
	_pad(th)


# Stain spots (x, z, radius) under every prop that sat here a long time.
func _stains(props: Array) -> Array:
	var out := []
	for p in props:
		var jp := p as JunkProp
		if jp == null:
			continue
		var r := jp.footprint() * jp.ground_stain
		if r <= 0.05:
			continue
		var at := to_local(jp.global_position) if jp.is_inside_tree() else jp.position
		out.append(Vector3(at.x, at.z, r))
	return out


func _add_generated(mi: MeshInstance3D) -> void:
	mi.set_meta("generated", true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	move_child(mi, 0)


# ---- dirt

# One flat calm colour per vertex. the soft sweep, patches and pebbles come from the ground.
# Shader (art/shaders/ground.gdshaderinc), scaled by the theme's ground_variation.
func _dirt(th: JunkTheme, stains: Array) -> void:
	var arena := _arena()
	var ax := arena.x * 0.5
	var az := arena.y * 0.5
	var hx := ax + margin
	var hz := az + margin
	var nx := int(hx * 2.0 / cell)
	var nz := int(hz * 2.0 / cell)

	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()

	for j in nz + 1:
		for i in nx + 1:
			var x := -hx + i * cell
			var z := -hz + j * cell
			var c := th.ground_a

			if absf(x) < ax + 3.0 and absf(z) < az + 4.0:
				c = _tracks_and_stains(th, c, x, z, stains)

			# Outside the fence: darker frame.
			var ox := maxf(absf(x) - ax, 0.0)
			var oz := maxf(absf(z) - az, 0.0)
			var od := Vector2(ox, oz).length()
			c = c.lerp(th.outside, smoothstep(0.0, 3.5, od) * 0.85)

			cols.append(Color(c.r, c.g, c.b))
			verts.append(Vector3(x, 0, z))
			norms.append(Vector3.UP)

	# Two triangles per cell.
	var idx := PackedInt32Array()
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			var b := a + 1
			var c2 := a + nx + 1
			var d2 := c2 + 1
			idx.append_array([a, b, c2, b, d2, c2])

	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = _fix_winding(idx, verts)

	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

	var mi := MeshInstance3D.new()
	mi.name = "Dirt"
	mi.mesh = m
	mi.material_override = Looks.ground()
	_add_generated(mi)


func _tracks_and_stains(th: JunkTheme, c: Color, x: float, z: float, stains: Array) -> Color:
	# Tyre tracks.
	var td := _track_dist(Vector2(x, z))
	if td < 0.35:
		c = c.lerp(th.dirt_dark, (1.0 - td / 0.35) * 0.3)

	# Stains under props: a firm core, short falloff.
	for s in stains:
		var sv: Vector3 = s
		var rr := sv.z * 1.3
		if absf(x - sv.x) > rr or absf(z - sv.y) > rr:
			continue
		var dd := Vector2(x - sv.x, z - sv.y).length()
		if dd < rr:
			c = c.lerp(th.dirt_dark, smoothstep(rr, rr * 0.4, dd) * 0.35)

	return c


# Make the triangles face up whatever godot's winding convention is.
func _fix_winding(idx: PackedInt32Array, v: PackedVector3Array) -> PackedInt32Array:
	var a := v[idx[0]]
	var b := v[idx[1]]
	var c := v[idx[2]]
	MeshKit.new()  # Makes sure the winding is calibrated.

	var s := (b - a).cross(c - a).dot(Vector3.UP)
	var want := MeshKit._wind
	if (s > 0.0 and want > 0) or (s < 0.0 and want < 0):
		return idx

	for t in range(0, idx.size(), 3):
		var tmp := idx[t + 1]
		idx[t + 1] = idx[t + 2]
		idx[t + 2] = tmp
	return idx


func _track_dist(p: Vector2) -> float:
	var best := 999.0
	if tracks.size() < 2:
		return best

	for k in [-0.5, 0.5]:
		for i in tracks.size() - 1:
			var a := tracks[i]
			var b := tracks[i + 1]
			var dir := (b - a).normalized()
			var side := Vector2(-dir.y, dir.x) * track_gauge * float(k)
			var near := Geometry2D.get_closest_point_to_segment(p, a + side, b + side)
			best = minf(best, near.distance_to(p))

	return best


# ---- far plane + pad

# Big flat plane under everything, the outside colour.
func _far(th: JunkTheme) -> void:
	var far := PlaneMesh.new()
	far.size = Vector2(400, 400)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = th.outside
	mat.roughness = 1.0

	var fm := MeshInstance3D.new()
	fm.name = "FarGround"
	fm.mesh = far
	fm.position.y = -0.02
	fm.material_override = mat
	_add_generated(fm)


# Cracked concrete slabs with dark gaps (one of the big value shapes of the map).
func _pad(th: JunkTheme) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var kit := MeshKit.new(rng, th)
	kit.ao_h = 0.0
	kit.face_jitter = 0.0

	var slab := 1.9
	var nx := int(pad_rect.size.x / slab)
	var nz := int(pad_rect.size.y / slab)

	for j in nz:
		for i in nx:
			if rng.randf() < 0.12:
				continue  # A missing slab here and there.

			var cx := pad_rect.position.x + (i + 0.5) * pad_rect.size.x / nx
			var cz := pad_rect.position.y + (j + 0.5) * pad_rect.size.y / nz
			var hw := pad_rect.size.x / nx * 0.5 - 0.05
			var hd := pad_rect.size.y / nz * 0.5 - 0.05
			var c := JunkTheme.vary(th.concrete, rng, 0.04)
			var yaw := rng.randf_range(-1.5, 1.5)
			var b := Basis(Vector3.UP, deg_to_rad(yaw))
			var y := 0.008 + rng.randf_range(0.0, 0.01)
			var p := Vector3(cx, y, cz)

			var c0 := p + b * Vector3(-hw, 0, -hd)
			var c1 := p + b * Vector3(hw, 0, -hd)
			var c2 := p + b * Vector3(hw, 0, hd)
			var c3 := p + b * Vector3(-hw, 0, hd)
			kit.quad(c0, c1, c2, c3, c, Vector3.UP)

	var mi := MeshInstance3D.new()
	mi.name = "Pad"
	mi.mesh = kit.commit()
	mi.material_override = Looks.ground()
	_add_generated(mi)
