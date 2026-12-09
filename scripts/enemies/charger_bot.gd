class_name ChargerBot
extends CyborgDummy
# level 3 bot, winds up then rams you

var _wind := 0.0
var _rush := 0.0
var _rest := 2.0
var _aim := Vector3.ZERO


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
		return
	if _wind > 0.0:
		_wind -= delta
		velocity = Vector3.ZERO
		torso.rotation.x = _wind - 0.6
		if _wind <= 0.0:
			_rush = 0.8
		return
	_rest -= delta
	var to := p.global_position - global_position
	to.y = 0
	if _rest <= 0.0 and to.length() < 7.0:
		_wind = 0.6
		_rest = 2.5
		_aim = to.normalized()
		rotation.y = atan2(_aim.x, _aim.z)
		return
	super(delta)
