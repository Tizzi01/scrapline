class_name SlowField
extends Node3D
# the SPELLS circle, robots inside crawl

const COL := Color(0.62, 0.38, 1.0)
const GROW := 1.2

var reach := 7.0
var hold := 5.0
var slow := 0.25
var radius := 0.0
var spawner: DummySpawner
var done := false

var _t := 0.0
var _rings: Array[MeshInstance3D] = []
var _glyph: Node3D
var _mat: StandardMaterial3D
var _glaze: StandardMaterial3D
var _slowed := {}


func start(at: Vector3, reach_m: float, hold_s: float, slow_k: float, sp: DummySpawner) -> void:
	reach = reach_m
	hold = hold_s
	slow = slow_k
	spawner = sp
	global_position = Vector3(at.x, 0.04, at.z)
	_build()


func _build() -> void:
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(COL, 0.85)
	_mat.emission_enabled = true
	_mat.emission = COL
	_mat.emission_energy_multiplier = 2.0

	for i in 3:
		var torus := TorusMesh.new()
		torus.inner_radius = 0.985 - 0.012 * i
		torus.outer_radius = 1.0
		torus.rings = 64
		torus.ring_segments = 5
		var mi := MeshInstance3D.new()
		mi.name = "SpellRing%d" % i
		mi.mesh = torus
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3(0.01, 1.0, 0.01)
		add_child(mi)
		_rings.append(mi)

	# runes
	_glyph = Node3D.new()
	_glyph.name = "Glyphs"
	add_child(_glyph)
	for i in 10:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 0.3, 0.02)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * i / 10.0
		mi.position = Vector3(sin(a), 0.2, cos(a))
		mi.rotation.y = a
		_glyph.add_child(mi)

	# floor glow
	var disc := CylinderMesh.new()
	disc.height = 0.01
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.radial_segments = 48
	var dm := _mat.duplicate() as StandardMaterial3D
	dm.albedo_color = Color(COL, 0.1)
	dm.emission_energy_multiplier = 0.5
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "SpellFloor"
	floor_mi.mesh = disc
	floor_mi.material_override = dm
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mi)
	_rings.append(floor_mi)

	_glaze = StandardMaterial3D.new()
	_glaze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glaze.albedo_color = Color(COL, 0.3)
	_glaze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


func _physics_process(dt: float) -> void:
	if done:
		return
	_t += dt
	var u := clampf(_t / GROW, 0.0, 1.0)
	radius = reach * (1.0 - pow(1.0 - u, 3.0))
	for i in _rings.size():
		var r := radius * (1.0 - 0.09 * i) if i < 3 else radius * 0.8
		_rings[i].scale = Vector3(maxf(r, 0.01), 1.0, maxf(r, 0.01))
	_glyph.scale = Vector3.ONE * maxf(radius * 0.9, 0.01)
	_glyph.rotation.y += dt * 0.8
	_apply()
	if _t >= GROW + hold:
		finish()


func _apply() -> void:
	var inside := {}
	if spawner != null and is_instance_valid(spawner):
		for d in spawner.all():
			var flat := d.global_position - global_position
			flat.y = 0.0
			if flat.length() <= radius:
				inside[d] = true
				if not _slowed.has(d):
					_slowed[d] = true
					d.slow_k = slow
					_set_glaze(d, true)
	for d in _slowed.keys():
		if not inside.has(d):
			_release(d)


func _release(d) -> void:
	_slowed.erase(d)
	if is_instance_valid(d):
		d.slow_k = 1.0
		_set_glaze(d, false)


func _set_glaze(n: Node, on: bool) -> void:
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if on and mi.material_overlay == null:
			mi.material_overlay = _glaze
		elif not on and mi.material_overlay == _glaze:
			mi.material_overlay = null


func slowed_count() -> int:
	return _slowed.size()


func finish() -> void:
	if done:
		return
	done = true
	for d in _slowed.keys():
		_release(d)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_mat, "albedo_color:a", 0.0, 0.4)
	for r in _rings:
		if r.material_override != _mat:
			tw.tween_property(r.material_override, "albedo_color:a", 0.0, 0.4)
	tw.chain().tween_callback(queue_free)


func _exit_tree() -> void:
	for d in _slowed.keys():
		_release(d)
