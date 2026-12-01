class_name PowerHelp
extends Node
# H (or the ? button, for phones) toggles a panel listing every power and every combo.
# The game pauses while it is open (this node, the panel and the ? button keep running to close it).

var _panel: PanelContainer = null
var _text: Label = null
var _button_built := false
var _seen: Dictionary = {}   # Power -> true once its first-use tip was shown


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # H must still close the panel while the game is paused
	for c in get_parent().get_children():
		if c is Power:
			c.activated.connect(_first_use_tip.bind(c))


# the first time each power is used this session, say what it does (bottom-centre, 2 seconds)
func _first_use_tip(p: Power) -> void:
	if _seen.has(p) or p.description == "":
		return
	_seen[p] = true
	var layer := Power.scene_of(self).get_node_or_null("HUD/Controls") as CanvasLayer
	if layer == null:
		return
	var tip := Label.new()
	tip.text = "%s: %s" % [p.label, p.description]
	tip.anchor_left = 0.5
	tip.anchor_right = 0.5
	tip.anchor_top = 1.0
	tip.anchor_bottom = 1.0
	tip.offset_left = -290.0   # narrow enough to clear the power grid on the left (ends at x 236)
	tip.offset_right = 290.0
	tip.offset_top = -620.0   # above the joystick and the combo bar (-560)
	tip.offset_bottom = -580.0
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD
	tip.add_theme_font_size_override("font_size", 20)
	tip.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	tip.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	tip.add_theme_constant_override("outline_size", 6)
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(tip)
	var tw := tip.create_tween()
	tw.tween_interval(2.0)
	tw.tween_property(tip, "modulate:a", 0.0, 0.5)
	tw.tween_callback(tip.queue_free)


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey):
		return
	var k := ev as InputEventKey
	if k.pressed and not k.echo and k.keycode == KEY_H:
		_toggle()
		get_viewport().set_input_as_handled()


func _process(_d: float) -> void:
	if not _button_built:
		_try_build_button()
	# keep cooldown numbers live while the panel is open
	if _panel != null and _panel.visible:
		_text.text = _build_text()


# round "?" button top-left, under hearts, score and combo (top-right belongs to the CAMERA and SLASH toggles)
func _try_build_button() -> void:
	var scene := Power.scene_of(self)
	if scene == null or scene.get("boot_done") != true:
		return
	var layer := scene.get_node_or_null("HUD/Controls") as CanvasLayer
	if layer == null:
		return
	_button_built = true

	var btn := Button.new()
	btn.name = "HelpButton"
	btn.text = "?"
	btn.offset_left = 16.0
	btn.offset_right = 72.0
	btn.offset_top = 162.0
	btn.offset_bottom = 218.0
	btn.add_theme_font_size_override("font_size", 30)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.1, 0.07, 0.05, 0.78)
	box.border_color = Color(1.0, 0.85, 0.3, 0.8)
	box.set_border_width_all(2)
	box.set_corner_radius_all(28)
	btn.add_theme_stylebox_override("normal", box)
	btn.add_theme_stylebox_override("hover", box)
	btn.add_theme_stylebox_override("pressed", box)
	btn.focus_mode = Control.FOCUS_NONE
	btn.process_mode = Node.PROCESS_MODE_ALWAYS   # still tappable while the game is paused
	btn.pressed.connect(_toggle)
	layer.add_child(btn)
	var bar := get_parent() as PowerBar
	if bar != null:
		bar.add_blocker(btn)   # tapping ? must not also swing the blade


func _toggle() -> void:
	if _panel == null:
		_build_panel()
	if _panel == null:
		return
	_panel.visible = not _panel.visible
	get_tree().paused = _panel.visible   # robots wait while you read
	if _panel.visible:
		_text.text = _build_text()


func _exit_tree() -> void:
	if _panel != null and _panel.visible:
		get_tree().paused = false   # never leave the game paused behind a closed scene


func _build_panel() -> void:
	var hud := Power.scene_of(self).get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return

	_panel = PanelContainer.new()
	_panel.name = "PowerHelp"
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -310.0
	_panel.offset_right = 310.0
	_panel.offset_top = -500.0   # about 50 lines of text
	_panel.offset_bottom = 500.0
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
	_text.add_theme_font_size_override("font_size", 14)
	_text.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_text)
	_panel.visible = false


func _build_text() -> String:
	var tracker := get_parent().get_node_or_null("KillTracker") as KillTracker
	var levels := get_parent().get_node_or_null("PowerLevels") as PowerLevels
	var streaks := get_parent().get_node_or_null("MultiKill") as MultiKill

	var lines: Array[String] = ["POWERS   (H to close)", ""]
	for c in get_parent().get_children():
		if c is Power:
			var p := c as Power
			var cd := "ready" if p.cd_frac() <= 0.0 else "%.1fs" % (p.cd_frac() * p.cooldown_time)
			var kills := tracker.kills_of(p) if tracker != null else 0
			var lv := levels.level_of(p) if levels != null else 1
			var hidden := "" if p.enabled else "   (hidden, SHOW in the POWERS panel)"
			lines.append("%d   %-6s  LV %d   cd %.1fs   %-5s  used %d  kills %d%s" % [p.key % 10, p.label, lv, p.cooldown_time, cd, p.uses, kills, hidden])
			if p.description != "":
				lines.append("      " + p.description)
			if p.max_note != "":
				lines.append("      at MAX: " + p.max_note)
	var combos := get_parent().get_node_or_null("ComboSystem") as ComboSystem
	lines.append("")
	if streaks != null:
		lines.append("best kill streak: %d" % streaks.best_chain)
	if combos != null:
		lines.append("combos landed: %d" % combos.combos_fired)
	var rush := get_parent().get_node_or_null("RushMode") as RushMode
	if rush != null:
		lines.append("best rush: %d kills" % rush.best)
	lines.append("")
	var found := combos.found_ever.size() if combos != null else 0
	var total := ComboSystem.COMBOS.size() + ComboSystem.TRIPLES.size()
	lines.append("COMBOS   (next power within 3 seconds)   found %d of %d" % [found, total])
	for table in [ComboSystem.COMBOS, ComboSystem.TRIPLES]:
		for combo_key in table:
			var combo_name: String = table[combo_key]
			var done := ""
			if combos != null and combos.landed.has(combo_name):
				done = "   (landed)"
			elif combos != null and combos.found_ever.has(combo_name):
				done = "   (found before)"
			lines.append("%s  =  %s%s" % [String(combo_key).replace("+", " then "), combo_name, done])
	lines.append("")
	lines.append("E spawn 4   X clear yard   R reset cooldowns   C free cooldowns   M slow motion")
	lines.append("Q overdrive   G fill the overdrive meter   P hide the HUD for clean footage")
	lines.append("I no damage (god mode)   F robots hold still (no walking, no attacks)")
	lines.append("T rush: 30 seconds, robots keep coming, count your kills")
	lines.append("K combo challenge: shows a combo you have not found yet, with its keys")
	return "\n".join(lines)
