class_name FloatStick
extends Control
## The joystick (owner spec, step 2): the base is FIXED in the bottom-left corner, inside the safe.
## Area. It never floats or follows the thumb; only the knob moves, and it stays inside the base.
## A touch near the base (grab_mult radii) takes the stick. Scaled radial dead zone, full speed at.
## Full_at of the radius. All sizes in settings/stick.tres (StickSettings).
## On PC the mouse acts as a finger (emulate_touch_from_mouse), and WASD / arrows also work.
## (The class keeps its old name so scenes and tests stay valid.).

@export var settings: StickSettings

var blockers: Array[Control] = []   ## Touches starting on these are ignored (debug panel, buttons).
var enabled := true                 ## ONE FINGER mode turns the stick off (and hides it).
var output := Vector2.ZERO
var touch_id := -1
var base := Vector2.ZERO            ## Fixed centre of the base (layout px).
var knob := Vector2.ZERO


func _ready() -> void:
	if settings == null:
		settings = load("res://settings/stick.tres") as StickSettings
	if settings == null:
		settings = StickSettings.new()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_place)
	_place()


func radius_px() -> float:
	return settings.radius_dp * UIStyle.DP


## The fixed base centre: bottom-left corner and safe area and offset.
func base_center() -> Vector2:
	var vp := size if size.x > 1.0 else get_viewport_rect().size
	var inset := UIStyle.bottom_left_inset(vp)
	var r := radius_px()
	return Vector2(inset.x + settings.offset_dp.x * UIStyle.DP + r, vp.y - inset.y - settings.offset_dp.y * UIStyle.DP - r)


func _place() -> void:
	base = base_center()
	if touch_id == -1:
		knob = base
	queue_redraw()


func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		release()
	visible = on


func active() -> bool:
	return touch_id != -1


## True if a press at p would take the stick (the slash input asks before it takes a finger).
func would_grab(p: Vector2) -> bool:
	if not enabled or not is_visible_in_tree() or _blocked(p):
		return false
	return p.distance_to(base) <= radius_px() * settings.grab_mult


func _input(e: InputEvent) -> void:
	handle_event(e)


func handle_event(e: InputEvent) -> bool:
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed and touch_id == -1:
			base = base_center()
			if not would_grab(t.position):
				return false
			touch_id = t.index
			knob = t.position
			_update()
			return true
		if not t.pressed and t.index == touch_id:
			release()
			return true
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		if d.index != touch_id:
			return false
		knob = d.position
		_update()
		return true
	return false


func release() -> void:
	touch_id = -1
	output = Vector2.ZERO
	knob = base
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
	var r := radius_px()
	var d := (knob - base) / r
	var m := d.length()
	if m <= settings.dead_zone:
		output = Vector2.ZERO
	else:
		output = d / m * clampf((m - settings.dead_zone) / (settings.full_at - settings.dead_zone), 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	if not enabled:
		return
	var r := radius_px()
	var kr := settings.knob_dp * UIStyle.DP
	var ink := Color(1, 1, 1)
	var on := touch_id != -1
	draw_circle(base, r, Color(0, 0, 0, 0.16 if on else 0.08))
	draw_arc(base, r, 0.0, TAU, 56, Color(ink, 0.34 if on else 0.18), 4.0, true)
	var k := base + (knob - base).limit_length(r - kr * 0.5)
	draw_circle(k, kr, Color(ink, 0.5 if on else 0.16))
