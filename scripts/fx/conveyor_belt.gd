@tool
class_name ConveyorBelt
extends Node3D
# a flat belt in the floor that carries stuff along its local +z
# drums and cut bits ride it through the static body's built in belt speed
# hinge and robots float, so the carry area pushes them by hand
# flush with the ground on purpose: hinge can't step onto anything taller than 5 cm

signal carried(body: Node3D)

@export var length := 6.0:
	set(v):
		length = maxf(1.0, v)
		_fit()
@export var width := 1.2:
	set(v):
		width = maxf(0.4, v)
		_fit()
@export var speed := 1.5:         # metres per second, below 0 runs it backwards
	set(v):
		speed = v
		_fit()
@export var running := true       # flip off to stop the belt

var _riders := {}

@onready var _body: StaticBody3D = $Body
@onready var _area: Area3D = $Carry


func _ready() -> void:
	_fit()
	if Engine.is_editor_hint():
		return
	_area.body_entered.connect(_on_enter)
	_area.body_exited.connect(_on_exit)


# size every part from the exports, so one knob changes the whole belt
func _fit() -> void:
	if not is_inside_tree():
		return

	var mesh := $Belt.mesh as PlaneMesh
	mesh.size = Vector2(width, length)
	var mat := $Belt.get_surface_override_material(0) as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("speed", speed if running else 0.0)
		mat.set_shader_parameter("length_m", length)

	($Body/Shape.shape as BoxShape3D).size = Vector3(width, 0.03, length)
	($Carry/Shape.shape as BoxShape3D).size = Vector3(width, 1.6, length)

	$RailL.size = Vector3(0.08, 0.04, length)
	$RailL.position.x = -width * 0.5 - 0.04
	$RailR.size = Vector3(0.08, 0.04, length)
	$RailR.position.x = width * 0.5 + 0.04

	if not Engine.is_editor_hint():
		_body.constant_linear_velocity = push() if running else Vector3.ZERO


# the belt's push in world space
func push() -> Vector3:
	var dir := global_basis.z
	dir.y = 0.0
	return dir.normalized() * speed


func set_running(on: bool) -> void:
	running = on
	_fit()


func _on_enter(body: Node3D) -> void:
	if body is CharacterBody3D:
		_riders[body] = true
		carried.emit(body)


func _on_exit(body: Node3D) -> void:
	_riders.erase(body)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or not running:
		return

	# floating bodies ignore the floor's belt speed, so slide them along
	var step := push() * delta
	for b in _riders.keys():
		if not is_instance_valid(b):
			_riders.erase(b)
			continue
		(b as CharacterBody3D).move_and_collide(step)
