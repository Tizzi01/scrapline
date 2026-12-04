@tool
class_name CraneHook
extends CsgLook
# an overhead hook that swings across a lane and throws whatever it catches
# the frame (beam and posts) is csg modelled in the editor and gets the yard look from CsgLook
# the Arm under the beam is swung by this script, its Hit area catches hinge and robots

signal caught(body: Node3D)

@export var swing_deg := 38.0     # how far the arm swings each way
@export var period := 3.2         # seconds for one swing there and back
@export var shove := 4.0          # how far a caught body is thrown
@export var damage := 0           # hearts it costs hinge, 0 = just the throw
@export var start_offset := 0.0   # where in the swing it starts

var _t := 0.0
var _arm: Node3D
var _hit: Area3D
var _cool := {}   # body -> swing time it can be caught again


func _ready() -> void:
	super()
	_arm = get_node_or_null("Arm")
	_hit = get_node_or_null("Arm/Hit")
	if _hit != null:
		_hit.collision_layer = 0
		_hit.collision_mask = 1 | CyborgDummy.LAYER_ENEMY   # hinge and the robots
	_t = start_offset
	_paint_arm()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or _arm == null:
		return
	_t += delta
	_arm.rotation.z = deg_to_rad(swing_deg) * sin(TAU * _t / period)

	if _hit == null:
		return
	for body in _hit.get_overlapping_bodies():
		if body is CharacterBody3D and _cool.get(body, -1.0) < _t:
			_cool[body] = _t + 1.0
			_throw(body)


# the way the hook is moving right now, flat, so a catch throws you along the swing
func swing_dir() -> Vector3:
	var forward := cos(TAU * _t / period) >= 0.0
	var d := global_transform.basis.x * (1.0 if forward else -1.0)
	d.y = 0.0
	return d.normalized() if d.length() > 0.01 else Vector3.RIGHT


func _throw(body: CharacterBody3D) -> void:
	var dir := swing_dir()
	caught.emit(body)

	# hinge with hearts: the same slide a robot hit gives him
	var health := body.get_node_or_null("HingeHealth") as HingeHealth
	if health != null:
		if damage > 0:
			health.take_hit(damage, dir)
		else:
			health.knock = dir * shove / 0.15
			health.knock_t = 0.15
		return

	# robots: thrown clear and they lose their arms on the way
	if body is CyborgDummy:
		(body as CyborgDummy).apply_cut(["arm_l", "arm_r"], dir + Vector3.UP * 0.3, 1.2)
	body.move_and_collide(dir * shove * 0.5)


# the swinging bits are not part of the csg bake, so they get a plain dark steel
func _paint_arm() -> void:
	if _arm == null:
		return
	var th := theme_res()
	for c in _arm.get_children():
		if c is CSGShape3D and (c as CSGShape3D).material == null:
			var m := StandardMaterial3D.new()
			m.albedo_color = th.steel_dark
			m.roughness = 0.6
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			(c as CSGShape3D).material = m
