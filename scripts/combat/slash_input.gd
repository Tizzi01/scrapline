class_name SlashInput
extends Control
# The drawing finger: any touch the stick does not take (mouse on pc) goes to the Slasher.
# Just forwards press / drag / release in screen pixels, touches on the debug ui are ignored.

var slasher: Slasher
var stick: FloatStick
var blockers: Array[Control] = []
var finger := -1
var last_pos := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(e: InputEvent) -> void:
	handle_event(e)


func handle_event(e: InputEvent) -> bool:
	if slasher == null:
		return false

	# Touch down / up.
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed and finger == -1:
			if _blocked(t.position):
				return false

			# The stick gets first dibs on its own touches.
			if stick != null and stick.enabled and (
					stick.touch_id == t.index or stick.would_grab(t.position)):
				return false

			finger = t.index
			last_pos = t.position
			slasher.press(t.position)
			return true

		if not t.pressed and t.index == finger:
			finger = -1
			slasher.release(t.position)
			return true

	elif e is InputEventScreenDrag:  # Drag, only our finger.
		var d := e as InputEventScreenDrag
		if d.index != finger:
			return false
		last_pos = d.position
		slasher.drag(d.position)
		return true

	return false


func _blocked(p: Vector2) -> bool:
	for c in blockers:
		if c != null and c.is_visible_in_tree() and c.get_global_rect().has_point(p):
			return true
	return false


# Window lost focus mid-draw, let go so the stroke does not get stuck.
func _notification(what: int) -> void:
	var lost_focus := (
			what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT)
	if lost_focus and finger != -1:
		finger = -1
		if slasher != null:
			slasher.release(last_pos)
