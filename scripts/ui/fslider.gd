class_name FSlider
extends Control
# Thumb-sized slider, godot's HSlider is tiny on a phone.

signal changed(v: float)

var min_v := 0.0
var max_v := 1.0
var step := 0.01
var value := 0.0
var dragging := false
const PAD := 30.0


func _init() -> void:
	custom_minimum_size = Vector2(0, 84)
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	focus_mode = Control.FOCUS_NONE


# Set without firing changed.
func set_value_silent(v: float) -> void:
	value = clampf(v, min_v, max_v)
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		dragging = (e as InputEventMouseButton).pressed
		if dragging:
			_set_from_x((e as InputEventMouseButton).position.x)
		accept_event()
	elif e is InputEventMouseMotion and dragging:
		_set_from_x((e as InputEventMouseMotion).position.x)
		accept_event()


func set_from_ratio(r: float) -> void:
	var v := snappedf(lerpf(min_v, max_v, clampf(r, 0.0, 1.0)), step)
	if not is_equal_approx(v, value):
		value = v
		queue_redraw()
		changed.emit(v)


func _set_from_x(x: float) -> void:
	set_from_ratio((x - PAD) / maxf(1.0, size.x - PAD * 2.0))


func _draw() -> void:
	var y := size.y * 0.5
	var r := clampf((value - min_v) / maxf(0.0001, max_v - min_v), 0.0, 1.0)
	var x := PAD + r * (size.x - PAD * 2.0)

	# Track, filled part, thumb.
	draw_line(Vector2(PAD, y), Vector2(size.x - PAD, y), Color(1, 1, 1, 0.14), 8.0, true)
	draw_line(Vector2(PAD, y), Vector2(x, y), UIStyle.accent(), 8.0, true)
	draw_circle(Vector2(x, y), 24.0, UIStyle.INK)
