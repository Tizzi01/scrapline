class_name RangedBot
extends CyborgDummy
# backs off and lobs orbs, makes you close the gap

var _cool := 1.5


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
