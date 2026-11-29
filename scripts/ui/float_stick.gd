class_name FloatStick
extends Control
## Floating joystick on the LEFT half (research/game5/mobile-feel-research.md section 1):
## The base appears under the thumb, 60 dp radius, scaled radial dead zone 0.12, full speed at 75%.
## Of the radius, the base follows the thumb past the rim, a faint ghost ring shows where to start.
## On PC the mouse acts as a finger (emulate_touch_from_mouse), and WASD / arrows also work.

@export var radius_dp := 60.0
@export var knob_dp := 24.0
@export var dead_zone := 0.12
@export var full_at := 0.75

var blockers: Array[Control] = []   ## Touches starting on these are ignored (debug panel, buttons).
var output := Vector2.ZERO
var touch_id := -1
var base := Vector2.ZERO
var knob := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func radius_px() -> float:
	return radius_dp * UIStyle.DP


func active() -> bool:
	return touch_id != -1


func _input(e: InputEvent) -> void:
	handle_event(e)


func handle_event(e: InputEvent) -> bool:
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed and touch_id == -1:
			if t.position.x > size.x * 0.5 or _blocked(t.position):
				return false
			touch_id = t.index
			base = t.position
			knob = base
			_update()
			return true
		if not t.pressed and t.index == touch_id:
			release()
			return true
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		if d.index != touch_id:
			return false
		var off := d.position - base
		var r := radius_px()
		if off.length() > r:
			base = d.position - off.normalized() * r
		knob = d.position
		_update()
		return true
	return false


func release() -> void:
	touch_id = -1
	output = Vector2.ZERO
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release()


func _blocked(p: Vector2) -> bool:
	for c in blockers:
		if c != null and c.is_visible_in_tree() and c.get_global_rect().has_point(p):
			return true
	return false


func _update() -> void:
	var d := (knob - base) / radius_px()
	var m := d.length()
	if m <= dead_zone:
		output = Vector2.ZERO
	else:
		output = d / m * clampf((m - dead_zone) / (full_at - dead_zone), 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var r := radius_px()
	var kr := knob_dp * UIStyle.DP
	var ink := Color(1, 1, 1)
	if touch_id == -1:
		var idle := Vector2(r + 40.0 * UIStyle.DP, size.y - r - 70.0 * UIStyle.DP)
		draw_arc(idle, r, 0.0, TAU, 48, Color(ink, 0.16), 4.0, true)
		draw_circle(idle, kr, Color(ink, 0.10))
		return
	draw_circle(base, r, Color(0, 0, 0, 0.12))
	draw_arc(base, r, 0.0, TAU, 48, Color(ink, 0.30), 4.0, true)
	var k := base + (knob - base).limit_length(r)
	draw_circle(k, kr, Color(ink, 0.45))
