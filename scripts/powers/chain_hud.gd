class_name ChainHUD
extends Node
# after a power that starts a combo, shows a countdown bar naming the power(s) that finish it

const WINDOW := ComboSystem.WINDOW

var _bar: ColorRect = null
var _lbl: Label = null
var _layer: CanvasLayer = null
var _ends_at := 0.0   # real seconds, same clock ComboSystem uses (hit-stop must not stretch the bar)
var _active := false


func _ready() -> void:
	for c in get_parent().get_children():
		if c is Power:
			c.activated.connect(_on_power.bind(c))


func _on_power(_fired: Power) -> void:
	# ComboSystem is an earlier sibling, so it has already counted this power: ask it what comes next
	var combos := get_parent().get_node_or_null("ComboSystem") as ComboSystem
	if combos == null:
		return
	# "WARP (Ghost Strike)": the button to press and the combo it lands
	var follows: Array[String] = []
	for option in combos.next_combos():
		var p := get_parent().get_node_or_null(String(option[0])) as Power
		follows.append("%s (%s)" % [p.label if p != null else option[0], option[1]])
	if follows.is_empty():
		return   # nothing to chain into, so no bar

	_ends_at = _now() + WINDOW
	if not _active:
		_active = true
		_build_ui()
	if _lbl != null:
		_lbl.text = "then " + " or ".join(follows)


func _build_ui() -> void:
	var hud := Power.scene_of(self).get_node_or_null("HUD") as Node
	if hud == null:
		return
	_layer = hud.get_node_or_null("Controls") as CanvasLayer
	if _layer == null:
		return

	# container centred, above the joystick's height (lower down it drew over the stick)
	var wrap := Control.new()
	wrap.name = "ChainWrap"
	wrap.anchor_left = 0.5
	wrap.anchor_top = 1.0
	wrap.anchor_right = 0.5
	wrap.anchor_bottom = 1.0
	wrap.grow_horizontal = Control.GROW_DIRECTION_BOTH
	wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	wrap.offset_left = -240.0   # wide enough for "then WARP (Ghost Strike) or BOLT (Shadow Bolt)"
	wrap.offset_right = 240.0
	wrap.offset_top = -560.0
	wrap.offset_bottom = -522.0
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(wrap)

	# label
	_lbl = Label.new()
	_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl.add_theme_font_size_override("font_size", 16)
	_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	_lbl.add_theme_constant_override("outline_size", 5)
	_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(_lbl)

	# track bar background
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bg.offset_top = -10.0
	bg.color = Color(0.1, 0.1, 0.1, 0.6)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(bg)

	# fill bar
	_bar = ColorRect.new()
	_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_bar.anchor_right = 1.0
	_bar.offset_top = -10.0
	_bar.color = Color(1.0, 0.75, 0.15, 0.85)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(_bar)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _process(_delta: float) -> void:
	if not _active:
		return
	var left := _ends_at - _now()
	if left <= 0.0:
		_active = false
		if _layer != null:
			var w := _layer.get_node_or_null("ChainWrap")
			if w != null:
				w.queue_free()
		_bar = null
		_lbl = null
		return

	# bar shrinks with the time left and goes from gold to red as the window runs out
	if _bar != null:
		var t := clampf(left / WINDOW, 0.0, 1.0)
		_bar.anchor_right = t
		_bar.color = Color(1.0, 0.3 + t * 0.5, 0.1, 0.85)
