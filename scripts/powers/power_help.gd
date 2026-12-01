class_name PowerHelp
extends Node
# H toggles a panel listing every power (key, name, cooldown) and every combo

var _panel: PanelContainer = null
var _text: Label = null


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey):
		return
	var k := ev as InputEventKey
	if k.pressed and not k.echo and k.keycode == KEY_H:
		_toggle()
		get_viewport().set_input_as_handled()


func _process(_d: float) -> void:
	# keep cooldown numbers live while the panel is open
	if _panel != null and _panel.visible:
		_text.text = _build_text()


func _toggle() -> void:
	if _panel == null:
		_build_panel()
	if _panel == null:
		return
	_panel.visible = not _panel.visible


func _build_panel() -> void:
	var hud := get_tree().current_scene.get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return

	_panel = PanelContainer.new()
	_panel.name = "PowerHelp"
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -230.0
	_panel.offset_right = 230.0
	_panel.offset_top = -260.0
	_panel.offset_bottom = 260.0
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.05, 0.04, 0.88)
	box.border_color = Color(1.0, 0.85, 0.3, 0.8)
	box.set_border_width_all(2)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", box)
	layer.add_child(_panel)

	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 16)
	_text.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_text)
	_panel.visible = false


func _build_text() -> String:
	var lines: Array[String] = ["POWERS   (H to close)", ""]
	for c in get_parent().get_children():
		if c is Power:
			var p := c as Power
			var cd := "ready" if p.cd_frac() <= 0.0 else "%.1fs" % (p.cd_frac() * p.cooldown_time)
			lines.append("%d   %-6s  cooldown %.1fs   %s" % [p.key % 10, p.label, p.cooldown_time, cd])
	lines.append("")
	lines.append("COMBOS   (second power within 3 seconds)")
	for combo_key in ComboSystem.COMBOS:
		lines.append("%s  =  %s" % [String(combo_key).replace("+", " then "), ComboSystem.COMBOS[combo_key]])
	lines.append("")
	lines.append("E spawn 4   R reset cooldowns   Q overdrive")
	return "\n".join(lines)
