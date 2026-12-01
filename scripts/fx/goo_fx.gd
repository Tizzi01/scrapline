class_name GooFx
extends Node3D
# glowing green goo: cartoony drop bursts + flat ground splats that pop in and fade (never gore)
# colours from the theme, amounts from slash.tres, everything calls burst() on the one GooFx

@export var max_splats := 40
@export var drops_per_burst := 22      ## at goo_amount 1
@export var splats_per_burst := 4      ## at goo_amount 1
@export var splat_size := Vector2(0.16, 0.42)  ## min / max radius (m)

var settings: SlashSettings
var splats: Array[Node3D] = []
var bursts := 0                         # counters (tests)
static var _drop_mat: StandardMaterial3D
static var _splat_mat: StandardMaterial3D
static var _drop_mesh: SphereMesh
var _rng := RandomNumberGenerator.new()
#3rd one right here :) 

func _ready() -> void:
	_rng.seed = 7
	top_level = true


static func drop_material() -> StandardMaterial3D:
	if _drop_mat == null:
		var th := JunkTheme.get_default()
		_drop_mat = StandardMaterial3D.new()
		_drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_drop_mat.albedo_color = th.goo
		_drop_mat.vertex_color_use_as_albedo = false
		_drop_mat.emission_enabled = true
		_drop_mat.emission = th.goo
		_drop_mat.emission_energy_multiplier = th.goo_glow
	return _drop_mat


static func splat_material() -> StandardMaterial3D:
	if _splat_mat == null:
		_splat_mat = StandardMaterial3D.new()
		_splat_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_splat_mat.vertex_color_use_as_albedo = true
		_splat_mat.vertex_color_is_srgb = true
		_splat_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_splat_mat.albedo_color = Color(1, 1, 1, 1)
		_splat_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_splat_mat.render_priority = 1
		_splat_mat.emission_enabled = false
	return _splat_mat


static func drop_mesh() -> SphereMesh:
	if _drop_mesh == null:
		_drop_mesh = SphereMesh.new()
		_drop_mesh.radius = 0.055
		_drop_mesh.height = 0.11
		_drop_mesh.radial_segments = 8
		_drop_mesh.rings = 4
		_drop_mesh.material = drop_material()
	return _drop_mesh


# burst at pos, flying mostly along the flat cut dir and up
func burst(pos: Vector3, dir: Vector3, strength := 1.0) -> void:
	var amt := (settings.goo_amount if settings != null else 1.0) * strength * Quality.goo_scale
	if amt <= 0.01:
		return
	bursts += 1
	var d := Vector3(dir.x, 0.0, dir.z)
	d = d.normalized() if d.length() > 0.01 else Vector3.FORWARD

	# the drops
	var p := CPUParticles3D.new()
	p.name = "GooBurst"
	p.mesh = drop_mesh()
	p.amount = maxi(4, roundi(drops_per_burst * amt))
	p.lifetime = 0.75
	p.one_shot = true
	p.explosiveness = 0.95
	p.local_coords = false
	p.direction = (d + Vector3.UP * 0.9).normalized()
	p.spread = 38.0
	p.initial_velocity_min = 2.4
	p.initial_velocity_max = 6.2
	p.gravity = Vector3(0, -16.0, 0)
	p.damping_min = 0.5
	p.damping_max = 1.5
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.5

	# shrink out at the end
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.7, 0.85))
	curve.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = curve
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.3, false).timeout.connect(p.queue_free)

	# splats land a moment later where the drops come down (ahead of the cut, spread sideways)
	var n := maxi(1, roundi(splats_per_burst * amt))
	var side := d.cross(Vector3.UP)
	for i in n:
		var dist := _rng.randf_range(0.25, 1.7) * (0.6 + 0.4 * minf(amt, 2.0))
		var at := Vector3(pos.x, 0.0, pos.z) + d * dist + side * _rng.randf_range(-0.6, 0.6)
		var r := _rng.randf_range(splat_size.x, splat_size.y) * (0.75 if i > 0 else 1.15)  # first one bigger
		var delay := 0.08 + dist * 0.12
		get_tree().create_timer(delay, false).timeout.connect(splat.bind(at, r))


# short trickle of drops from a flying part, stops by itself
static func drip(parent: Node3D, seconds: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "GooDrip"
	p.mesh = drop_mesh()
	p.amount = maxi(2, Quality.drip)
	p.lifetime = 0.45
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.2
	p.gravity = Vector3(0, -14.0, 0)
	p.scale_amount_min = 0.35
	p.scale_amount_max = 0.8
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.emitting = true

	# turn it off after `seconds`. Connected to p itself (not a lambda holding p): if the part is
	# cleaned up first, Godot drops the connection quietly instead of printing "Lambda capture was freed"
	parent.get_tree().create_timer(seconds, false).timeout.connect(p.set.bind("emitting", false))
	return p


# one flat goo splat on the ground (pops in, stays, fades)
func splat(at: Vector3, radius: float) -> Node3D:
	var th := JunkTheme.get_default()
	var mi := MeshInstance3D.new()
	mi.name = "GooSplat"
	mi.mesh = _pooled_splat(th)   # a few unit shapes built once (no mesh building per splat)
	var mat := splat_material().duplicate() as StandardMaterial3D
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(at.x, 0.018 + 0.0015 * (splats.size() % 6), at.z)  # tiny y steps, no z-fight
	mi.rotation.y = _rng.randf_range(0.0, TAU)
	mi.scale = Vector3(0.2 * radius, 1.0, 0.2 * radius)

	# pop, hold, fade, free
	var life := settings.splat_life if settings != null else 6.0
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(1.15 * radius, 1.0, 1.15 * radius), 0.07)
	tw.tween_property(mi, "scale", Vector3(radius, 1.0, radius), 0.08)
	tw.tween_interval(maxf(0.1, life - 1.2))
	tw.tween_property(mat, "albedo_color:a", 0.0, 1.0)
	tw.tween_callback(func() -> void:
		splats.erase(mi)
		mi.queue_free())

	# cap, oldest go first
	splats.append(mi)
	while splats.size() > mini(max_splats, Quality.max_splats):
		var old: Node3D = splats.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	return mi


static var _splat_pool: Array[ArrayMesh] = []


func _pooled_splat(th: JunkTheme) -> ArrayMesh:
	if _splat_pool.size() < 6:
		_splat_pool.append(_splat_mesh(1.0, th))
		return _splat_pool[_splat_pool.size() - 1]
	return _splat_pool[_rng.randi_range(0, _splat_pool.size() - 1)]


func _splat_mesh(radius: float, th: JunkTheme) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# wobbly lobed outline
	var segs := 20
	var ph := _rng.randf_range(0.0, TAU)
	var lob := _rng.randi_range(4, 7)
	var pts: Array[Vector3] = []
	for i in segs:
		var a := TAU * float(i) / segs
		var f := 1.0 + 0.22 * sin(lob * a + ph) + 0.08 * sin(3.0 * a + ph * 2.0)
		pts.append(Vector3(cos(a), 0, sin(a)) * radius * f)

	# fan from the centre, bright core to dark edge
	var core := th.goo.lerp(th.goo_dark, 0.15)
	var edge := th.goo_dark
	MeshKit.new()  # makes sure MeshKit._wind is measured
	for i in segs:
		var a := pts[i]
		var b := pts[(i + 1) % segs]
		var tri := [Vector3.ZERO, a, b]
		var cs := [core, edge, edge]
		var same_side := (a.cross(b).dot(Vector3.UP) > 0.0) == (MeshKit._wind > 0)
		var order := [0, 1, 2] if same_side else [0, 2, 1]
		for k in order:
			st.set_color(cs[k])
			st.set_normal(Vector3.UP)
			st.add_vertex(tri[k])

	# a few satellite drops
	for j in 3:
		var a := _rng.randf_range(0.0, TAU)
		var c := Vector3(cos(a), 0, sin(a)) * radius * _rng.randf_range(1.25, 1.6)
		var rr := radius * _rng.randf_range(0.08, 0.16)
		for i in 8:
			var a0 := TAU * i / 8.0
			var a1 := TAU * (i + 1) / 8.0
			var p0 := c + Vector3(cos(a0), 0, sin(a0)) * rr
			var p1 := c + Vector3(cos(a1), 0, sin(a1)) * rr
			var same_side2 := ((p0 - c).cross(p1 - c).dot(Vector3.UP) > 0.0) == (MeshKit._wind > 0)
			var order2 := [c, p0, p1] if same_side2 else [c, p1, p0]
			for v in order2:
				st.set_color(core)
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
	return st.commit()
