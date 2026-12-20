class_name RangedBot
extends CyborgDummy
# backs off and lobs orbs, makes you close the gap

var _cool := 1.5
var _mark: StandardMaterial3D


func _ready() -> void:
	super()
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	m.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.8, 0.3, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.7, 0.2, 0.9)
	m.material_override = mat
	_mark = mat
	model.add_child(m)
	m.position = Vector3(0, 1.55, 0)


func _walk(delta: float) -> void:
	var p := get_node_or_null("../../Player") as Node3D
	if p == null:
		super(delta)
		return
	var to := p.global_position - global_position
	to.y = 0.0
	var d := to.length()
	var dir := to.normalized()
	if d < 5.0:
		velocity = -dir * settings.walk_speed * slow_k
	elif d > 9.0:
		velocity = dir * settings.walk_speed * slow_k
	else:
		velocity = Vector3.ZERO
	move_and_slide()
	position.y = 0.0
	if dir.length() > 0.1:
		rotation.y = atan2(dir.x, dir.z)
	_cool -= delta
	if _mark != null:
		var charge := clampf(1.0 - _cool / 0.6, 0.0, 1.0) if d < 12.0 else 0.0
		_mark.emission_energy_multiplier = 1.0 + charge * 4.0
	if _cool <= 0.0 and d < 12.0 and dazed <= 0.0:
		_cool = 2.2
		_fire(p)


func _fire(p: Node3D) -> void:
	var from := global_position + Vector3.UP * 0.9
	var orb := EnemyOrb.new()
	orb.dir = (p.global_position + Vector3.UP * 0.8 - from).normalized()
	orb.target = p
	get_parent().add_child(orb)
	orb.global_position = from + orb.dir * 0.5
	Sfx.play_at(self, "swing", from)
