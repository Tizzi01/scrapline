class_name PlayerVisual
extends Node3D
## VISUALS ONLY, on the Player's ModelPivot. It turns the model to the facing direction and adds a.
## Small walk bob and lean. It never moves the body, so any model can be dropped in.
## A model may optionally implement:
## Set_move_amount(ratio: float) (0 idle .. 1 full run, e.g. to blend run animations).
## The model's front must face -Z (Godot's forward).

@export var bob_height := 0.035
@export var bob_speed := 13.0
@export var lean_deg := 7.0

var model: Node3D
var lunge := Vector3.ZERO      ## World offset toward the blade tip (Slasher, visual only).
var _lunge := Vector3.ZERO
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
	# A swing turns the whole body toward the blade (hinge_model.gd springs).
	var sw: float = model.get("swing_w") if "swing_w" in model else 0.0
	if sw > 0.0:
		var by: float = model.get("swing_body_yaw")
		rotation.y = lerp_angle(p.facing, by, clampf(sw, 0.0, 1.0))
		if model.get("swing_active"):
			p.facing = by
	_lunge = _lunge.lerp(lunge, 1.0 - exp(-14.0 * delta))
	position = Vector3(_lunge.x, 0.0, _lunge.z)
	var r := p.speed_ratio()
	_t += delta * bob_speed * clampf(r, 0.0, 1.0)
	_lean = lerpf(_lean, r, 1.0 - exp(-10.0 * delta))
	model.position.y = absf(sin(_t)) * bob_height * clampf(r, 0.0, 1.0)
	model.rotation.x = -deg_to_rad(lean_deg) * _lean
	if model.has_method("set_move_amount"):
		model.call("set_move_amount", r)
