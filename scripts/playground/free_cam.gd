class_name FreeCam
extends Node
# the playground's free camera: right-drag (two fingers on a phone) orbits around hinge,
# the wheel or a pinch zooms. the left button and the stick keep playing the game as normal
# the CamRig is paused while this is on, turning it off snaps the camera straight back

const PITCH_MIN := 5.0
const PITCH_MAX := 85.0
const DIST_MIN := 3.0
const DIST_MAX := 40.0
const ORBIT_SPEED := 0.25     # degrees per screen pixel
const PINCH_SPEED := 1.0

var rig: CamRig
var stick: FloatStick
var slash_input: SlashInput
var yaw := 0.0
var pitch := 55.0
var distance := 12.0

var _touches := {}            # finger index -> screen position
var _pinch_len := 0.0
var _pinch_mid := Vector2.ZERO


func start(cam_rig: CamRig, s: FloatStick, si: SlashInput) -> void:
	rig = cam_rig
	stick = s
	slash_input = si
	pitch = clampf(rig.settings.pitch, PITCH_MIN, PITCH_MAX)
	distance = clampf(rig.settings.distance, DIST_MIN, DIST_MAX)
	yaw = 0.0
	rig.set_process(false)
	apply()


func stop() -> void:
	if rig != null:
		rig.set_process(true)
		rig.snap()


func _process(_d: float) -> void:
	apply()   # hinge can still get thrown around, keep looking at him


func focus() -> Vector3:
	return rig._goal() if rig != null else Vector3.ZERO


func apply() -> void:
	if rig == null or rig.cam == null:
		return
	var f := focus()
	var p := deg_to_rad(pitch)
	var y := deg_to_rad(yaw)
	var off := Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * distance
	rig.cam.position = f + off
	rig.cam.look_at(f, Vector3.UP)


func orbit(delta_px: Vector2) -> void:
	yaw -= delta_px.x * ORBIT_SPEED
	pitch = clampf(pitch + delta_px.y * ORBIT_SPEED, PITCH_MIN, PITCH_MAX)


func zoom(factor: float) -> void:
	distance = clampf(distance * factor, DIST_MIN, DIST_MAX)


# the left button is the sword, so the camera only listens to the right button and the wheel
# on a phone one finger still slashes, two fingers together orbit, spreading them zooms
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(0.9)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.1)

	elif e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			orbit(mm.relative)

	elif e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
		else:
			_touches.erase(t.index)
		_pinch_len = _pinch_distance()
		_pinch_mid = _pinch_middle()

	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		if not _touches.has(d.index):
			return
		_touches[d.index] = d.position
		if _touches.size() >= 2:
			var now := _pinch_distance()
			var mid := _pinch_middle()
			if _pinch_len > 1.0 and now > 1.0:
				zoom(pow(_pinch_len / now, PINCH_SPEED))
				orbit(mid - _pinch_mid)
			_pinch_len = now
			_pinch_mid = mid

	elif e is InputEventMagnifyGesture:
		zoom(1.0 / maxf((e as InputEventMagnifyGesture).factor, 0.01))


func _pinch_distance() -> float:
	if _touches.size() < 2:
		return 0.0
	var pts := _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)


func _pinch_middle() -> Vector2:
	if _touches.size() < 2:
		return Vector2.ZERO
	var pts := _touches.values()
	return ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
