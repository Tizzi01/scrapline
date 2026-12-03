class_name MoltenHurt
extends Area3D
# molten metal: burns hinge if he walks in, spits cut robot bits back out
# goes on an Area3D inside a molten pool, sized by its collision shape

signal burned(at: Vector3)

@export var damage := 1
@export var spit := 5.0          # how hard bits get tossed up
@export var spit_every := 0.6    # wait between tosses for the same bit

var _player: Player
var _bits := {}   # body -> time left till its next toss


func _ready() -> void:
	body_entered.connect(_on_enter)
	body_exited.connect(_on_exit)


func _on_enter(body: Node3D) -> void:
	if body is Player:
		_player = body
	elif body is RigidBody3D and not _is_junk(body):
		_bits[body] = 0.0


func _on_exit(body: Node3D) -> void:
	if body == _player:
		_player = null
	_bits.erase(body)


func _physics_process(delta: float) -> void:
	if _player != null:
		_burn(_player)

	for b in _bits.keys():
		if not is_instance_valid(b):
			_bits.erase(b)
			continue

		_bits[b] -= delta
		if _bits[b] <= 0.0:
			_spit(b)
			_bits[b] = spit_every


# take_hit has its own invuln timer, so calling it every frame is fine
func _burn(p: Player) -> void:
	var health := p.get_node_or_null("HingeHealth") as HingeHealth
	if health == null or health.invuln > 0.0 or not health.alive:
		return

	health.take_hit(damage, out_dir(p.global_position))
	burned.emit(p.global_position)


func _spit(b: RigidBody3D) -> void:
	var kick := out_dir(b.global_position) * spit * 0.4 + Vector3.UP * spit
	b.apply_central_impulse(kick * b.mass)


# flat direction from the middle of the pool out to the thing
func out_dir(at: Vector3) -> Vector3:
	var d := at - global_position
	d.y = 0.0
	if d.length() < 0.01:
		return Vector3.FORWARD
	return d.normalized()


# pushable drums and tyres are rigid bodies too, leave them be
func _is_junk(body: Node) -> bool:
	var n := body.get_parent()
	while n != null and n != get_tree().current_scene:
		if n is JunkProp:
			return true
		n = n.get_parent()
	return false
