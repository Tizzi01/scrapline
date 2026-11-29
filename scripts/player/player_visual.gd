class_name PlayerVisual
extends Node3D
# Visuals only on the ModelPivot: turns the model to the facing, walk bob and lean, never moves the body.
# A model can have set_move_amount(ratio) (0 idle .. 1 full run), front faces -Z.

@export var bob_height := 0.035
@export var bob_speed := 13.0
@export var lean_deg := 7.0

var model: Node3D
var lunge := Vector3.ZERO      # Extra visual offset (the swing doesn't use it, SwingPose moves Root).
var _lunge := Vector3.ZERO
var _t := 0.0
var _lean := 0.0


func _ready() -> void:
	# The model is saved in player.tscn as our child (Hinge), so just pick it up.
	if model == null:
		for c in get_children():
			if c is Node3D:
				model = c as Node3D
				break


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

	# A mode A swing holds the facing (SwingPose turns him, then hands it back via Player.facing).
	var held: bool = model.get("swing_hold") if "swing_hold" in model else false
	if not held:
		rotation.y = p.facing
	_lunge = _lunge.lerp(lunge, 1.0 - exp(-14.0 * delta))
	position = Vector3(_lunge.x, 0.0, _lunge.z)

	# Walk bob and lean by speed.
	var r := p.speed_ratio()
	_t += delta * bob_speed * clampf(r, 0.0, 1.0)
	_lean = lerpf(_lean, r, 1.0 - exp(-10.0 * delta))
	model.position.y = absf(sin(_t)) * bob_height * clampf(r, 0.0, 1.0)
	model.rotation.x = -deg_to_rad(lean_deg) * _lean
	if model.has_method("set_move_amount"):
		model.call("set_move_amount", r)
