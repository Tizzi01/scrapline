class_name PlayerVisual
extends Node3D
## VISUALS ONLY, on the Player's ModelPivot. It turns the model to the facing direction and adds a
## small walk bob and lean. It never moves the body, so any model can be dropped in.
## A model may optionally implement:
##   set_move_amount(ratio: float)  (0 idle .. 1 full run, e.g. to blend run animations)
## The model's front must face -Z (Godot's forward).

@export var bob_height := 0.035
@export var bob_speed := 13.0
@export var lean_deg := 7.0

var model: Node3D
var _t := 0.0
var _lean := 0.0


func set_model(m: Node3D) -> void:
	if model != null:
		model.queue_free()
	model = m
	if model != null:
		add_child(model)


func _process(delta: float) -> void:
	var p := get_parent() as Player
	if p == null or model == null:
		return
	rotation.y = p.facing
	var r := p.speed_ratio()
	_t += delta * bob_speed * clampf(r, 0.0, 1.0)
	_lean = lerpf(_lean, r, 1.0 - exp(-10.0 * delta))
	model.position.y = absf(sin(_t)) * bob_height * clampf(r, 0.0, 1.0)
	model.rotation.x = -deg_to_rad(lean_deg) * _lean
	if model.has_method("set_move_amount"):
		model.call("set_move_amount", r)
