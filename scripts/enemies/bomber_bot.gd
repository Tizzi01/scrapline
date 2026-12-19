class_name BomberBot
extends CyborgDummy
# rushes you and blows up, cut it early or get clear

var _fuse := -1.0
var _core: StandardMaterial3D


func _ready() -> void:
	super()
	var c := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.26
	sm.height = 0.52
	c.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.25, 0.1)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.3, 0.08)
	m.emission_energy_multiplier = 2.0
	c.material_override = m
	_core = m
	model.add_child(c)
	c.position = Vector3(0, 0.75, 0.28)


func _walk(delta: float) -> void:
	var p := get_node_or_null("../../Player") as Node3D
	if p == null:
		super(delta)
		return
	var to := p.global_position - global_position
	to.y = 0.0
	var d := to.length()
	var dir := to.normalized()
	if _fuse < 0.0 and d < 2.2:
		_fuse = 0.85
	if _fuse >= 0.0:
		_fuse -= delta
		velocity = Vector3.ZERO
		move_and_slide()
		if _core != null:
			_core.emission_energy_multiplier = 2.0 + absf(sin(_fuse * 28.0)) * 4.0
		if _fuse <= 0.0:
			_boom(p)
		return
	velocity = dir * settings.walk_speed * 1.3 * slow_k
	move_and_slide()
	position.y = 0.0
	if dir.length() > 0.1:
		rotation.y = atan2(dir.x, dir.z)


func _boom(p: Node3D) -> void:
	var to := p.global_position - global_position
	to.y = 0.0
	if to.length() < 2.8:
		var hh := p.get_node_or_null("HingeHealth") as HingeHealth
		if hh != null:
			var kb := to.normalized() if to.length() > 0.1 else Vector3.BACK
			hh.take_hit(2, kb)
	Sfx.play_at(get_parent(), "kill", global_position + Vector3.UP)
	_burst()
	queue_free()


func _burst() -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.4
	sm.height = 0.8
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.6, 0.2)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.4, 0.1)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	get_parent().add_child(mi)
	mi.global_position = global_position + Vector3.UP
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 6.0, 0.35)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.35)
	tw.set_parallel(false)
	tw.tween_callback(mi.queue_free)
