class_name ChainHUD
extends Node
# shows a "CHAIN!" countdown bar for the 3-second combo window after any power

const WINDOW := 3.0

var _bar: ColorRect = null
var _lbl: Label = null
var _layer: CanvasLayer = null
var _timer := 0.0
var _active := false


func _ready() -> void:
	for c in get_parent().get_children():
		if c is Power:
			c.activated.connect(_on_power)


func _on_power() -> void:
	_timer = WINDOW
	if not _active:
		_active = true
		_build_ui()


func _build_ui() -> void:
	var hud := get_tree().current_scene.get_node_or_null("HUD") as Node
	if hud == null:
		return
	_layer = hud.get_node_or_null("Controls") as CanvasLayer
	if _layer == null:
		return

	# container at bottom-center, above the power buttons
	var wrap := Control.new()
	wrap.name = "ChainWrap"
	wrap.anchor_left = 0.5
	wrap.anchor_top = 1.0
	wrap.anchor_right = 0.5
	wrap.anchor_bottom = 1.0
	wrap.grow_horizontal = Control.GROW_DIRECTION_BOTH
	wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	wrap.offset_left = -80.0
	wrap.offset_right = 80.0
	wrap.offset_top = -260.0
	wrap.offset_bottom = -234.0
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(wrap)

	# label
	_lbl = Label.new()
	_lbl.text = "CHAIN!"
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


func _process(delta: float) -> void:
	if not _active:
		return
	_timer -= delta
	if _timer <= 0.0:
		_active = false
		_timer = 0.0
		if _layer != null:
			var w := _layer.get_node_or_null("ChainWrap")
			if w != null:
				w.queue_free()
		_bar = null
		_lbl = null
		return

	# update fill width
	if _bar != null:
		_bar.anchor_right = clampf(_timer / WINDOW, 0.0, 1.0)
		# pulse color as window runs out
		var t := _timer / WINDOW
		_bar.color = Color(1.0, 0.3 + t * 0.5, 0.1, 0.85)
