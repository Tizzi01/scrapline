@tool
class_name ClangFx
extends Node3D
# The CLANG when the blade hits junk it can't cut: hot sparks, a warm flash, dizzy stars while stunned.
# The Slasher owns one, no textures (CPUParticles3D and plain meshes, works on web too).

@export var sparks_per_burst := 24     ## At SPARKS 1.
@export var star_count := 3
@export var star_radius := 0.36        ## Orbit radius over the head (m).
@export var star_height := 2.0         ## Orbit height over HINGE's feet (m, he is 1.73 m).

var bursts := 0                         # Counters (tests).
var last_spark_count := 0
var stars: Array[MeshInstance3D] = []
var _star_follow: Node3D
var _star_left := 0.0
var _star_total := 0.3
var _star_t := 0.0

static var _spark_mat: StandardMaterial3D
static var _star_mat: StandardMaterial3D
static var _spark_mesh: BoxMesh
static var _star_mesh: ArrayMesh
const SPARK_COL := Color(1.0, 0.86, 0.5)
const STAR_COL := Color(1.0, 0.9, 0.35)


func _ready() -> void:
	top_level = true
	if Engine.is_editor_hint() and get_tree().edited_scene_root == self:
		_editor_preview()  # Only when clang_fx.tscn itself is open.


# Editor only: show the dizzy stars and one spark so you can see what you're tuning.
func _editor_preview() -> void:
	for i in star_count:
		var a := TAU * float(i) / maxf(1.0, star_count)
		var mi := MeshInstance3D.new()
		mi.mesh = star_mesh()
		mi.position = Vector3(cos(a) * star_radius, star_height, sin(a) * star_radius * 0.8)
		add_child(mi)

	var spark := MeshInstance3D.new()
	spark.mesh = spark_mesh()
	spark.position = Vector3(0.6, 0.5, 0)
	spark.rotation.z = -0.6
	add_child(spark)


static func spark_material() -> StandardMaterial3D:
	if _spark_mat == null:
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_mat.albedo_color = SPARK_COL
	return _spark_mat


static func star_material() -> StandardMaterial3D:
	if _star_mat == null:
		_star_mat = StandardMaterial3D.new()
		_star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_star_mat.albedo_color = STAR_COL
		_star_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_star_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_star_mat.render_priority = 2
	return _star_mat


# Thin streak, the particles turn its Y axis along their velocity.
static func spark_mesh() -> BoxMesh:
	if _spark_mesh == null:
		_spark_mesh = BoxMesh.new()
		_spark_mesh.size = Vector3(0.045, 0.38, 0.045)   # Big enough to read from the game camera.
		_spark_mesh.material = spark_material()
	return _spark_mesh


# Flat five-point star (XY, billboarded by its material), ~0.26 m across.
static func star_mesh() -> ArrayMesh:
	if _star_mesh == null:
		var v := PackedVector3Array()
		var outer := 0.13
		var inner := 0.058
		for i in 5:
			var a0 := TAU * float(i) / 5.0
			var a1 := a0 + TAU / 10.0
			var p0 := Vector3(sin(a0), cos(a0), 0) * outer
			var p1 := Vector3(sin(a1), cos(a1), 0) * inner
			var pm := Vector3(sin(a0 - TAU / 10.0), cos(a0 - TAU / 10.0), 0) * inner
			for q in [Vector3.ZERO, pm, p0, Vector3.ZERO, p0, p1]:
				v.append(q)

		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		_star_mesh = ArrayMesh.new()
		_star_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_star_mesh.surface_set_material(0, star_material())
	return _star_mesh


# Sparks at `at` off a surface with `normal`, thrown back against the swing dir.
func burst(at: Vector3, normal: Vector3, dir: Vector3, amount := 1.0) -> int:
	var n := roundi(sparks_per_burst * amount * Quality.goo_scale)
	last_spark_count = n
	if n <= 0:
		return 0
	bursts += 1

	# Flat swing dir and flat surface normal.
	var d := Vector3(dir.x, 0.0, dir.z)
	d = d.normalized() if d.length() > 0.01 else Vector3.FORWARD
	var nf := Vector3(normal.x, 0.0, normal.z)
	nf = nf.normalized() if nf.length() > 0.01 else -d

	# The spark particles.
	var p := CPUParticles3D.new()
	p.name = "Sparks"
	p.mesh = spark_mesh()
	p.amount = maxi(3, n)
	p.lifetime = 0.42
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.particle_flag_align_y = true
	p.direction = (nf * 0.75 - d * 0.45 + Vector3.UP * 0.55).normalized()
	p.spread = 58.0
	p.initial_velocity_min = 3.5
	p.initial_velocity_max = 10.5
	p.gravity = Vector3(0, -18.0, 0)
	p.damping_min = 2.0
	p.damping_max = 5.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3

	# Shrink out over their life.
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.6, 0.7))
	curve.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = curve
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Fire and clean up.
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.3, false).timeout.connect(p.queue_free)
	return p.amount


# Dizzy stars over `follow` for `seconds` (game time), calling again restarts them.
func dizzy(follow: Node3D, seconds: float) -> void:
	_star_follow = follow
	_star_total = maxf(seconds, 0.01)
	_star_left = _star_total
	_star_t = 0.0
	if stars.is_empty():
		for i in star_count:
			var mi := MeshInstance3D.new()
			mi.name = "Star%d" % i
			mi.mesh = star_mesh()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			stars.append(mi)
	for s in stars:
		s.visible = true
	_place_stars()


func stop_dizzy() -> void:
	_star_left = 0.0
	for s in stars:
		s.visible = false


func dizzy_on() -> bool:
	return _star_left > 0.0


func _place_stars() -> void:
	if _star_follow == null or not is_instance_valid(_star_follow):
		return
	var c := _star_follow.global_position + Vector3.UP * star_height
	var k := clampf(_star_left / _star_total, 0.0, 1.0)

	# Pop in quickly, shrink away over the last part.
	var sc := minf(1.0, _star_t / 0.05) * smoothstep(0.0, 0.3, k)

	# Orbit and a little bob and pulse each.
	for i in stars.size():
		var a := _star_t * 11.0 + TAU * float(i) / stars.size()
		var s := stars[i]
		s.global_position = c + Vector3(cos(a) * star_radius,
				sin(_star_t * 17.0 + i * 2.1) * 0.05,
				sin(a) * star_radius * 0.8)
		s.scale = Vector3.ONE * maxf(0.01, sc * (0.85 + 0.25 * sin(_star_t * 23.0 + i)))


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _star_left <= 0.0:
		return
	_star_left -= delta
	_star_t += delta
	if _star_left <= 0.0:
		stop_dizzy()
		return
	_place_stars()
