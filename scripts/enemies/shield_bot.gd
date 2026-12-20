class_name ShieldBot
extends CyborgDummy
# shield on its front, only cuttable from behind

var _shield_mat: StandardMaterial3D


func _ready() -> void:
	super()
	var sh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.95, 1.1, 0.12)
	sh.mesh = bm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.55, 0.58, 0.68)
	sh.material_override = m
	_shield_mat = m
	model.add_child(sh)
	sh.position = Vector3(0, 0.7, 0.72)


func _walk(delta: float) -> void:
	var p := get_node_or_null("../../Player") as Node3D
	if p == null:
		super(delta)
		return
	var to := p.global_position - global_position
	to.y = 0.0
	var dir := to.normalized()
	velocity = dir * settings.walk_speed * 0.8 * slow_k if to.length() > 1.6 else Vector3.ZERO
	move_and_slide()
	position.y = 0.0
	var hh := p.get_node_or_null("HingeHealth") as HingeHealth
	if hh != null and to.length() < 1.9:
		hh.take_hit(1, dir)
	if dir.length() > 0.1:
		rotation.y = atan2(dir.x, dir.z)


func apply_cut(hits: Array[String], dir: Vector3, power := 1.0) -> String:
	var p := get_node_or_null("../../Player") as Node3D
	if alive and p != null:
		var to := p.global_position - global_position
		to.y = 0.0
		var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
		if to.normalized().dot(fwd) > 0.25:
			_block()
			return ""
	var res := super(hits, dir, power)
	if res == "part":
		dazed = maxf(dazed, 0.6)
	return res


func _block() -> void:
	Sfx.play_at(self, "clang", global_position + Vector3.UP * 1.0)
	if _shield_mat != null:
		_shield_mat.emission_enabled = true
		_shield_mat.emission = Color(1.0, 0.95, 0.8)
		var tw := create_tween()
		tw.tween_property(_shield_mat, "emission_energy_multiplier", 0.0, 0.25).from(3.0)
