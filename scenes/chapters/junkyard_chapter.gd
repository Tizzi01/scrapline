class_name JunkyardChapter
extends Node3D
## Chapter 1, JUNKYARD. This node owns the elements that are not props: the ground, the sun and sky,.
## And the invisible safety walls. The props themselves are placed in `layout` (a separate scene,.
## Res://scenes/chapters/junkyard_layout.tscn) so they can be moved or swapped freely.
## Colours, sun and fog come from `palette` (res://themes/junkyard.tres).

signal built

@export var palette: JunkTheme
@export var layout: PackedScene
@export var arena_size := Vector2(22, 26)          ## Walkable floor, metres (x by z), centred on 0.
@export var spawn := Vector3(0, 0, 4.5)
@export var ground_margin := 16.0                  ## Ground drawn beyond the fence.
@export var ground_cell := 0.5                     ## Ground grid size (smaller = finer dirt shapes).
@export var pad_rect := Rect2(-9.6, -12.9, 8.2, 5.4)  ## Cracked concrete pad (x, z, with, d).
## Tyre tracks: centre line from the gate into the yard (x, z points).
@export var tracks := PackedVector2Array([Vector2(0, 16), Vector2(0.3, 12), Vector2(1.2, 8), Vector2(2.8, 4.5), Vector2(4.8, 1.8), Vector2(6.0, 0.0)])
@export var track_gauge := 1.6

var sun: DirectionalLight3D
var world_env: WorldEnvironment
var layout_root: Node3D
var is_built := false
var build_ms := {}


func theme_res() -> JunkTheme:
	return palette if palette != null else JunkTheme.get_default()


## Builds the chapter over several frames. progress(0..1) is called after each real step, and.
## Step(name) when a new kind of work starts (the loading screen shows it).
func build(progress: Callable = Callable(), step: Callable = Callable()) -> void:
	var th := theme_res()
	if step.is_valid():
		step.call("LIGHTING THE YARD")
	Looks.reset_from_theme()
	_lighting(th)
	_walls()
	_report(progress, 0.08)
	await get_tree().process_frame
	# Props: instance the layout, then add its children back a few per frame.
	var props: Array[Node] = []
	if layout != null:
		layout_root = layout.instantiate() as Node3D
		for c in layout_root.get_children():
			props.append(c)
			c.owner = null
			layout_root.remove_child(c)
		add_child(layout_root)
	if step.is_valid():
		step.call("LAYING THE GROUND")
	var t0 := Time.get_ticks_msec()
	var stains := _stains(props)
	_ground(th, stains)
	build_ms["ground"] = Time.get_ticks_msec() - t0
	_report(progress, 0.25)
	await get_tree().process_frame
	# Add props in time slices (~40 ms of work per frame) so the bar moves but frames are few.
	if step.is_valid():
		step.call("PILING THE JUNK")
	t0 = Time.get_ticks_msec()
	var slice := Time.get_ticks_msec()
	for i in props.size():
		layout_root.add_child(props[i])
		if Time.get_ticks_msec() - slice > 40 and i < props.size() - 1:
			_report(progress, 0.25 + 0.7 * float(i + 1) / props.size())
			await get_tree().process_frame
			slice = Time.get_ticks_msec()
	build_ms["props"] = Time.get_ticks_msec() - t0
	_report(progress, 0.96)
	print("JUNKYARD build ms: ", build_ms)
	is_built = true
	built.emit()


func _report(progress: Callable, v: float) -> void:
	if progress.is_valid():
		progress.call(v)


func apply_theme() -> void:
	_lighting(theme_res())


func _lighting(th: JunkTheme) -> void:
	if world_env == null:
		world_env = WorldEnvironment.new()
		world_env.name = "Sky"
		add_child(world_env)
		sun = DirectionalLight3D.new()
		sun.name = "Sun"
		add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = th.background
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = th.ambient_color
	env.ambient_light_energy = th.ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 5.0
	env.fog_enabled = th.fog_enabled
	env.fog_light_color = th.fog_color
	env.fog_density = th.fog_density
	world_env.environment = env
	var el := deg_to_rad(th.sun_elevation)
	var az := deg_to_rad(th.sun_azimuth)
	var to_sun := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
	sun.transform = Transform3D(Basis.looking_at(-to_sun, Vector3.UP), Vector3(0, 20, 0))
	sun.light_color = th.sun_color
	sun.light_energy = th.sun_energy_toon if Looks.outline_on else th.sun_energy
	sun.shadow_enabled = true
	sun.shadow_blur = th.shadow_blur
	sun.shadow_opacity = th.shadow_opacity
	sun.shadow_bias = 0.1
	sun.shadow_normal_bias = 2.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	# Shadows must look the same wherever the player walks: a FIXED range that covers every camera.
	# Preset, and no distance fade (a fade makes shadows lighter toward the top of the screen and.
	# Darker as you walk toward them).
	sun.directional_shadow_max_distance = th.shadow_distance
	sun.directional_shadow_fade_start = 1.0
	sun.light_angular_distance = 1.0


func _walls() -> void:
	var hx := arena_size.x * 0.5
	var hz := arena_size.y * 0.5
	var sb := StaticBody3D.new()
	sb.name = "Walls"
	sb.add_to_group("solid")
	add_child(sb)
	var t := 3.0
	var h := 6.0
	var defs := [
		[Vector3(hx * 2.0 + t * 2.0, h, t), Vector3(0, h * 0.5, -hz - t * 0.5)],
		[Vector3(hx * 2.0 + t * 2.0, h, t), Vector3(0, h * 0.5, hz + t * 0.5)],
		[Vector3(t, h, hz * 2.0 + t * 2.0), Vector3(-hx - t * 0.5, h * 0.5, 0)],
		[Vector3(t, h, hz * 2.0 + t * 2.0), Vector3(hx + t * 0.5, h * 0.5, 0)]]
	for d in defs:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = d[0]
		cs.shape = bs
		cs.position = d[1]
		sb.add_child(cs)
	# Floor for rigid props (the player floats and never touches it).
	var fl := CollisionShape3D.new()
	fl.shape = WorldBoundaryShape3D.new()
	sb.add_child(fl)


func _stains(props: Array[Node]) -> Array:
	var out := []
	for p in props:
		if p is JunkProp:
			var jp := p as JunkProp
			var r := jp.footprint() * jp.ground_stain
			if r > 0.05:
				out.append(Vector3(jp.position.x, jp.position.z, r))
	return out


func _ground(th: JunkTheme, stains: Array) -> void:
	var hx := arena_size.x * 0.5 + ground_margin
	var hz := arena_size.y * 0.5 + ground_margin
	var nx := int(hx * 2.0 / ground_cell)
	var nz := int(hz * 2.0 / ground_cell)
	# One slow light / dark sweep only: the crisp patches and the gravel are painted by the ground.
	# Shader (art/shaders/ground.gdshaderinc), so there is no per-vertex grain or blurry blotches.
	var n1 := FastNoiseLite.new()
	n1.seed = 11
	n1.frequency = 1.0 / maxf(5.0, th.ground_variation_scale)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	var ax := arena_size.x * 0.5
	var az := arena_size.y * 0.5
	for j in nz + 1:
		for i in nx + 1:
			var x := -hx + i * ground_cell
			var z := -hz + j * ground_cell
			var c := th.ground_a.lerp(th.ground_b, smoothstep(-0.45, 0.45, n1.get_noise_2d(x, z)))
			if absf(x) < ax + 3.0 and absf(z) < az + 4.0:
				# Tyre tracks.
				var td := _track_dist(Vector2(x, z))
				if td < 0.35:
					c = c.lerp(th.dirt_dark, (1.0 - td / 0.35) * 0.45)
				# Stains under props (elements that sat here a long time): a firm core, short falloff.
				for s in stains:
					var sv: Vector3 = s
					var rr := sv.z * 1.3
					if absf(x - sv.x) > rr or absf(z - sv.y) > rr:
						continue
					var dd := Vector2(x - sv.x, z - sv.y).length()
					if dd < rr:
						c = c.lerp(th.dirt_dark, smoothstep(rr, rr * 0.6, dd) * 0.42)
			# Outside the fence: darker frame.
			var ox := maxf(absf(x) - ax, 0.0)
			var oz := maxf(absf(z) - az, 0.0)
			var od := Vector2(ox, oz).length()
			c = c.lerp(th.outside, smoothstep(0.0, 3.5, od) * 0.85)
			cols.append(Color(c.r, c.g, c.b))
			verts.append(Vector3(x, 0, z))
			norms.append(Vector3.UP)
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
	mi.name = "Ground"
	mi.mesh = m
	mi.material_override = Looks.ground()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Far plane under everything.
	var far := PlaneMesh.new()
	far.size = Vector2(400, 400)
	var fm := MeshInstance3D.new()
	fm.name = "FarGround"
	fm.mesh = far
	fm.position.y = -0.02
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = th.outside
	fmat.roughness = 1.0
	fm.material_override = fmat
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fm)
	_pad(th)


## Make the ground triangles face up whatever Godot's winding convention is.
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


## Cracked concrete slabs with dark gaps (one of the big value shapes of the map).
func _pad(th: JunkTheme) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var kit := MeshKit.new(rng, th)
	kit.ao_h = 0.0
	kit.face_jitter = 0.0
	var cell := 1.9
	var nx := int(pad_rect.size.x / cell)
	var nz := int(pad_rect.size.y / cell)
	for j in nz:
		for i in nx:
			if rng.randf() < 0.12:
				continue
			var cx := pad_rect.position.x + (i + 0.5) * pad_rect.size.x / nx
			var cz := pad_rect.position.y + (j + 0.5) * pad_rect.size.y / nz
			var hw := pad_rect.size.x / nx * 0.5 - 0.05
			var hd := pad_rect.size.y / nz * 0.5 - 0.05
			var c := JunkTheme.vary(th.concrete, rng, 0.04)
			var yaw := rng.randf_range(-1.5, 1.5)
			var b := Basis(Vector3.UP, deg_to_rad(yaw))
			var y := 0.008 + rng.randf_range(0.0, 0.01)
			var p := Vector3(cx, y, cz)
			kit.quad(p + b * Vector3(-hw, 0, -hd), p + b * Vector3(hw, 0, -hd), p + b * Vector3(hw, 0, hd), p + b * Vector3(-hw, 0, hd), c, Vector3.UP)
	var mi := MeshInstance3D.new()
	mi.name = "Pad"
	mi.mesh = kit.commit()
	mi.material_override = Looks.ground()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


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
			var d := Geometry2D.get_closest_point_to_segment(p, a + side, b + side).distance_to(p)
			best = minf(best, d)
	return best
