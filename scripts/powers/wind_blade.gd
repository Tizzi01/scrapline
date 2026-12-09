class_name WindBlade
extends Node3D
# WINDCUT's shot, needle or wave

enum { NEEDLE, WAVE }

const COL_CORE := Color(0.92, 0.97, 1.0)
const COL_WIND := Color(0.55, 0.8, 1.0)

var kind := NEEDLE
var dir := Vector3.FORWARD
var speed := 30.0
var range_m := 20.0
var half_w := 0.1   # cut half width
var slasher: Slasher
var flown := 0.0
var cuts := 0
var hit_junk := false
var done := false
var path := PackedVector3Array()   # world points of the drawn line, empty = straight
var _path_i := 0

var _mat: StandardMaterial3D
var _wisps: CPUParticles3D


static func needle(sl: Slasher, at: Vector3, d: Vector3) -> WindBlade:
	var b := WindBlade.new()
	b.name = "Needle"
	b.kind = NEEDLE
	b.speed = 34.0
	b.range_m = 22.0
	b.half_w = 0.14
	b._launch(sl, at, d)
	return b


static func wave(sl: Slasher, at: Vector3, d: Vector3) -> WindBlade:
	var b := WindBlade.new()
	b.name = "WindWave"
	b.kind = WAVE
	b.speed = 26.0
	b.range_m = 16.0
	b.half_w = 1.1
	b._launch(sl, at, d)
	return b


func _launch(sl: Slasher, at: Vector3, d: Vector3) -> void:
	slasher = sl
	dir = Vector3(d.x, 0.0, d.z).normalized() if Vector2(d.x, d.z).length() > 1e-3 else Vector3.FORWARD
	Power.scene_of(sl).add_child(self)
	global_position = at
	look_at(at + dir, Vector3.UP)   # -Z is the way it flies
	_build()


func _material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1, 1, 1, 1)
	m.emission_enabled = true
	m.emission = COL_WIND
	m.emission_energy_multiplier = 2.5
	return m


func _build() -> void:
	_mat = _material()
	if kind == NEEDLE:
		_box(Vector3(0.06, 0.06, 1.0), Vector3(0, 0, 0.1), Color(COL_CORE, 1.0))
		_box(Vector3(0.16, 0.16, 1.7), Vector3(0, 0, 0.6), Color(COL_WIND, 0.35))
	else:
		_crescent()
	_wisps = CPUParticles3D.new()
	_wisps.amount = Power.fx_amount(14 if kind == NEEDLE else 22)
	_wisps.lifetime = 0.35
	_wisps.direction = Vector3.BACK
	_wisps.spread = 20.0 if kind == NEEDLE else 70.0
	_wisps.initial_velocity_min = 1.0
	_wisps.initial_velocity_max = 3.0
	_wisps.gravity = Vector3.ZERO
	_wisps.scale_amount_min = 0.03
	_wisps.scale_amount_max = 0.08 if kind == NEEDLE else 0.14
	_wisps.color = Color(COL_WIND, 0.8)
	_wisps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_wisps.emission_box_extents = Vector3(0.05, 0.05, 0.3) if kind == NEEDLE else Vector3(1.0, 0.25, 0.2)
	add_child(_wisps)


func _box(size: Vector3, at: Vector3, col: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.position = at
	mi.material_override = _mat
	mi.set_instance_shader_parameter("tint", col)
	# a box has no vertex colours, own material per box
	var m := _mat.duplicate() as StandardMaterial3D
	m.vertex_color_use_as_albedo = false
	m.albedo_color = col
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _crescent() -> void:
	const N := 18
	const R := 1.45
	const HALF := deg_to_rad(62.0)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var lo := Vector3.UP * -0.32
	var hi := Vector3.UP * 0.32
	var prev := Vector3.INF
	var prev_a := 0.0
	for i in N + 1:
		var a := -HALF + 2.0 * HALF * float(i) / N
		var p := Vector3(sin(a) * R, 0.0, -cos(a) * R + R)   # apex on z = 0, tips swept back
		if prev != Vector3.INF:
			var fade0 := 1.0 - pow(absf(prev_a) / HALF, 2.0)
			var fade1 := 1.0 - pow(absf(a) / HALF, 2.0)
			for v in [prev + lo, prev + hi, p + hi, prev + lo, p + hi, p + lo]:
				verts.append(v)
			var c0 := Color(COL_CORE.lerp(COL_WIND, 1.0 - fade0), 0.9 * fade0)
			var c1 := Color(COL_CORE.lerp(COL_WIND, 1.0 - fade1), 0.9 * fade1)
			for c in [c0, c0, c1, c0, c1, c1]:
				cols.append(c)
		prev = p
		prev_a = a
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _physics_process(dt: float) -> void:
	if done or slasher == null or not is_instance_valid(slasher):
		return
	var step := speed * dt
	var from := global_position
	if _path_i < path.size():   # rides the drawn line first
		var seg := path[_path_i] - from
		seg.y = 0.0
		if seg.length() <= step: _path_i += 1
		elif seg.length() > 1e-3:
			dir = seg.normalized()
			look_at(from + dir, Vector3.UP)
	var to := from + dir * step

	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	if slasher.player != null:
		q.exclude = [slasher.player.get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		to = hit["position"]
		global_position = to
		_cut(from, to)
		hit_junk = true
		_finish()
		return

	global_position = to
	_cut(from, to)
	flown += step
	if flown >= range_m:
		_finish()


func _cut(from: Vector3, to: Vector3) -> void:
	var before := slasher.cuts
	slasher._cut_capsule(Vector2(from.x, from.z), Vector2(to.x, to.z), half_w, dir, speed)
	cuts += slasher.cuts - before


func _finish() -> void:
	done = true
	if _wisps != null:
		_wisps.emitting = false
	if hit_junk:
		slasher._impact(global_position, false, 1.0, COL_WIND, 1.2, 0.16)
	var t := 0.1 if hit_junk else 0.28
	var tw := create_tween().set_parallel(true)
	for c in get_children():
		var mi := c as MeshInstance3D
		if mi != null and mi.material_override is StandardMaterial3D:
			tw.tween_property(mi.material_override, "albedo_color:a", 0.0, t)
	if not hit_junk:
		tw.tween_property(self, "scale", Vector3(1.6, 0.4, 1.6), t)
	tw.chain().tween_interval(0.4)
	tw.chain().tween_callback(queue_free)
