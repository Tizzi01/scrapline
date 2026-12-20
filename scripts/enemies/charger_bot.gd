class_name ChargerBot
extends CyborgDummy
# level 3 bot, winds up then rams you

var _wind := 0.0
var _rush := 0.0
var _rest := 2.0
var _aim := Vector3.ZERO
var _tell_mat: StandardMaterial3D


func _walk(delta: float) -> void:
	var p := get_node_or_null("../../Player") as Node3D
	if p == null:
		super(delta)
		return
	if _rush > 0.0:
		_rush -= delta
		velocity = _aim * settings.walk_speed * 5.0 * slow_k
		move_and_slide()
		position.y = 0.0
		var hh := p.get_node_or_null("HingeHealth") as HingeHealth
		if hh != null and global_position.distance_to(p.global_position) < 1.3:
			hh.take_hit(1, _aim)
		if _rush <= 0.0:
			dazed = 0.5
		return
	if _wind > 0.0:
		_wind -= delta
		velocity = Vector3.ZERO
		torso.rotation.x = _wind - 0.6
		if _wind <= 0.0:
			_rush = 0.8
			_tell(false)
		return
	_rest -= delta
	var to := p.global_position - global_position
	to.y = 0
	if _rest <= 0.0 and to.length() < 7.0:
		_wind = 0.6
		_tell(true)
		_rest = 2.5
		_aim = to.normalized()
		rotation.y = atan2(_aim.x, _aim.z)
		return
	super(delta)


func _tell(on: bool) -> void:
	if _tell_mat == null:
		_tell_mat = StandardMaterial3D.new()
		_tell_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_tell_mat.albedo_color = Color(1, 0.2, 0.15, 0.6)
		_tell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for m in _meshes:
		if is_instance_valid(m):
			m.material_overlay = _tell_mat if on else null
