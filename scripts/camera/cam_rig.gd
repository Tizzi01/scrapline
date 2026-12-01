class_name CamRig
extends Node3D
# follows the target from a fixed pitch + distance, no yaw (up on screen is always -Z)
# all values live in settings (camera.tres) and can change live

@export var settings: CamSettings
@export var target_path: NodePath

var target: Node3D
var cam: Camera3D
var focus := Vector3.ZERO
var shake_offset := Vector3.ZERO   # camera shake (juice.gd), added on top of the follow


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if settings == null:
		settings = CamSettings.new()
	else:
		settings = settings.duplicate()

	# the Camera is saved in main.tscn under CamRig, made here if missing
	cam = get_node_or_null("Camera") as Camera3D
	if cam == null:
		cam = Camera3D.new()
		cam.name = "Camera"
		cam.near = 0.5
		cam.far = 220.0
		add_child(cam)
	cam.current = true
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if target == null and not target_path.is_empty():
		target = get_node_or_null(target_path) as Node3D
	snap()


func _goal() -> Vector3:
	if target == null:
		return focus
	var p := target.get_global_transform_interpolated().origin if target.is_inside_tree() else target.position
	return p + Vector3(0, settings.aim_height, 0)


# jump straight to the target (no smoothing this frame)
func snap() -> void:
	focus = _goal()
	apply()


func _process(delta: float) -> void:
	# the follow uses real time, so slow-mo and hit-stop never make the camera stutter
	delta = delta / maxf(Engine.time_scale, 0.0001) if Engine.time_scale > 0.0 else 0.0
	var g := _goal()
	if settings.smoothing <= 0.001:
		focus = g
	else:
		focus = focus.lerp(g, 1.0 - exp(-delta / settings.smoothing))
	apply()


func apply() -> void:
	if cam == null:
		return
	var p := deg_to_rad(clampf(settings.pitch, 1.0, 90.0))
	cam.position = focus + Vector3(0.0, sin(p), cos(p)) * settings.distance + shake_offset
	cam.rotation = Vector3(-p, 0.0, 0.0)
	cam.fov = settings.fov


func apply_preset(preset: String) -> bool:
	if not settings.presets.has(preset):
		return false
	var v: Vector4 = settings.presets[preset]
	settings.pitch = v.x
	settings.distance = v.y
	settings.fov = v.z
	settings.smoothing = v.w
	apply()
	return true


# look angle below the horizon, measured from the real camera (tests)
func measured_pitch() -> float:
	var fwd := -cam.global_transform.basis.z
	return rad_to_deg(asin(clampf(-fwd.y, -1.0, 1.0)))


func copy_text() -> String:
	return "cam pitch=%d dist=%.1f fov=%d smooth=%.2f" % [roundi(settings.pitch), settings.distance,
			roundi(settings.fov), settings.smoothing]

#this is the 2nd easter egg, I think I will add 4 or 5
