class_name DebugPanel
extends Control
# Debug panels: CAMERA (camera and look sliders, presets, fps readout) and SLASH (every slash value).
# Every slider shows "value (default x)", tap the value = back to default, RESET = all back.

var rig: CamRig
var toggle: Button
var panel: PanelContainer
var copy_box: TextEdit
var copy_note: Label
var fps_label: Label
var outline_btn: Button
var sliders := {}        # Key to FSlider.
var values := {}         # Key to value Button (tap = default).
var cam_defaults := {}   # Key to value at start (for RESET).
var reset_btn: Button
var preset_buttons := {} # Name to Button.
var last_copy := ""
var _fps_t := 0.0
var on_look_changed: Callable  # Main.gd, re-applies the sun for the look.
var sun: DirectionalLight3D     # Chapter sun for SHADOW SOFT, set before setup().

# ---- slash panel stuff (step 2)
var slasher: Slasher
var spawner: DummySpawner
var stick: FloatStick
var slash_toggle: Button
var slash_panel: PanelContainer
var slash_sliders := {}   # Key to FSlider.
var slash_values := {}    # Key to value Button (tap = default).
var slash_rows := {}      # Key to row VBox (name and value, slider, hint).
var slash_reset_btn: Button
var advanced_btn: Button
var advanced_box: VBoxContainer
var advanced_open := false
var mode_buttons := {}    # 0 / 1 to Button.
var style_buttons := {}   # 0 draw then release / 1 live to Button.
var quality_buttons := {} # -1 auto / 0 low / 1 med / 2 high -> Button
var quality: Quality      # Main.gd sets it.
var walker_btn: Button
var slash_copy_box: TextEdit
var slash_last_copy := ""

const ROWS := [
	["pitch", "PITCH", 45.0, 90.0, 1.0, "%d deg"],
	["distance", "DISTANCE", 8.0, 45.0, 0.5, "%.1f m"],
	["fov", "FOV", 15.0, 75.0, 1.0, "%d deg"],
	["smoothing", "SMOOTHING", 0.0, 0.6, 0.01, "%.2f s"],
	["outline_width", "LINE WIDTH", 0.0, 0.08, 0.001, "%.3f m"],  # Theme outline_width, live.
	["shadow_soft", "SHADOW SOFT", 0.0, 6.0, 0.1, "%.1f"],         # Theme shadow_blur, live.
	["sun_height", "SUN HEIGHT", 15.0, 89.0, 1.0, "%d deg"],      # Theme sun_elevation, live.
	["ground_var", "GROUND VAR", 0.0, 2.0, 0.05, "%.2f"],          # Theme ground_variation, live.
]


# ---- camera panel

func setup(r: CamRig) -> void:
	rig = r
	theme = UIStyle.gui_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := UIStyle.top_inset(get_viewport_rect().size)

	# Toggle button top right.
	toggle = Button.new()
	toggle.name = "CamToggle"
	toggle.text = "CAMERA"
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.custom_minimum_size = Vector2(230, 112)
	toggle.anchor_left = 1.0
	toggle.anchor_right = 1.0
	toggle.offset_left = -24 - 230
	toggle.offset_right = -24
	toggle.offset_top = top
	toggle.offset_bottom = top + 112
	toggle.pressed.connect(func() -> void: set_open(not panel.visible))
	add_child(toggle)

	# The panel itself.
	panel = PanelContainer.new()
	panel.name = "CamPanel"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.045, 0.045, 0.86)
	sb.set_corner_radius_all(26)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 18
	sb.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", sb)
	panel.anchor_right = 1.0
	panel.offset_left = 24
	panel.offset_right = -24
	panel.offset_top = top + 112 + 14
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)

	# Fps line.
	fps_label = Label.new()
	fps_label.add_theme_font_size_override("font_size", 28)
	fps_label.add_theme_color_override("font_color", UIStyle.MUTED)
	v.add_child(fps_label)

	# Sliders, grab the start values first so RESET has them.
	for row in ROWS:
		cam_defaults[row[0]] = _value(row[0])
	for row in ROWS:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var l := Label.new()
		l.text = row[1]
		l.custom_minimum_size = Vector2(200, 0)
		l.add_theme_font_override("font", UIStyle.bold(1))
		l.add_theme_font_size_override("font_size", 28)
		h.add_child(l)

		var s := FSlider.new()
		s.name = "Slider_" + String(row[0])
		s.min_v = row[2]
		s.max_v = row[3]
		s.step = row[4]
		var key: String = row[0]
		s.changed.connect(func(val: float) -> void: _on_slider(key, val))
		h.add_child(s)

		var vl := _value_button(func() -> void: reset_cam_slider(key))
		vl.custom_minimum_size = Vector2(310, 0)
		h.add_child(vl)
		v.add_child(h)
		sliders[key] = s
		values[key] = vl

	# Presets.
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 12)
	for pname in ["TOP 90", "STEEP 70", "ARCHERO 55"]:
		var b := Button.new()
		b.text = pname
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 112)
		var pn: String = pname
		b.pressed.connect(func() -> void: apply_preset(pn))
		ph.add_child(b)
		preset_buttons[pname] = b
	v.add_child(ph)

	# Outline / copy / reset row.
	var oh := HBoxContainer.new()
	oh.add_theme_constant_override("separation", 12)
	outline_btn = Button.new()
	outline_btn.focus_mode = Control.FOCUS_NONE
	outline_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outline_btn.custom_minimum_size = Vector2(0, 112)
	outline_btn.pressed.connect(func() -> void: set_outline(not Looks.outline_on))
	oh.add_child(outline_btn)
	var cb := Button.new()
	cb.text = "COPY VALUES"
	cb.focus_mode = Control.FOCUS_NONE
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cb.custom_minimum_size = Vector2(0, 112)
	cb.pressed.connect(_on_copy)
	oh.add_child(cb)
	reset_btn = Button.new()
	reset_btn.name = "CamReset"
	reset_btn.text = "RESET"
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.custom_minimum_size = Vector2(0, 112)
	reset_btn.pressed.connect(reset_camera)
	oh.add_child(reset_btn)
	v.add_child(oh)

	# Copy box and note.
	copy_box = TextEdit.new()
	copy_box.name = "CopyBox"
	copy_box.editable = false
	copy_box.context_menu_enabled = true
	copy_box.custom_minimum_size = Vector2(0, 124)  # Two lines, the line got longer.
	copy_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	v.add_child(copy_box)
	copy_note = Label.new()
	copy_note.add_theme_font_size_override("font_size", 26)
	copy_note.add_theme_color_override("font_color", UIStyle.MUTED)
	copy_note.autowrap_mode = TextServer.AUTOWRAP_WORD
	copy_note.text = "Tap COPY VALUES, then paste the line to us. Tap a value to put that slider back to its default; RESET puts them all back."
	v.add_child(copy_note)

	panel.visible = false
	sync()


func blockers() -> Array[Control]:
	var a: Array[Control] = [toggle, panel]
	if slash_toggle != null:
		a.append(slash_toggle)
		a.append(slash_panel)
	return a


func set_open(on: bool) -> void:
	panel.visible = on
	toggle.text = "CLOSE" if on else "CAMERA"
	if on and slash_panel != null:
		set_slash_open(false)
	sync()


# ---- slash panel

func setup_slash(sl: Slasher, sp: DummySpawner, st: FloatStick) -> void:
	slasher = sl
	spawner = sp
	stick = st
	var top := UIStyle.top_inset(get_viewport_rect().size)

	# Toggle, sits left of the CAMERA one.
	slash_toggle = Button.new()
	slash_toggle.name = "SlashToggle"
	slash_toggle.text = "SLASH"
	slash_toggle.focus_mode = Control.FOCUS_NONE
	slash_toggle.anchor_left = 1.0
	slash_toggle.anchor_right = 1.0
	slash_toggle.offset_left = -24 - 230 - 16 - 200
	slash_toggle.offset_right = -24 - 230 - 16
	slash_toggle.offset_top = top
	slash_toggle.offset_bottom = top + 112
	slash_toggle.pressed.connect(func() -> void: set_slash_open(not slash_panel.visible))
	add_child(slash_toggle)

	# Panel and scroll.
	slash_panel = PanelContainer.new()
	slash_panel.name = "SlashPanel"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.045, 0.045, 0.86)
	sb.set_corner_radius_all(26)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 16
	sb.content_margin_bottom = 18
	slash_panel.add_theme_stylebox_override("panel", sb)
	slash_panel.anchor_right = 1.0
	slash_panel.anchor_bottom = 1.0
	slash_panel.offset_left = 24
	slash_panel.offset_right = -24
	slash_panel.offset_top = top + 112 + 14
	slash_panel.offset_bottom = -160
	slash_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(slash_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	slash_panel.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	scroll.add_child(v)

	# Control mode buttons.
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 12)
	for m in [[0, "A  STICK + DRAW"], [1, "B  ONE FINGER"]]:
		var b := Button.new()
		b.text = m[1]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 104)
		var mm: int = m[0]
		b.pressed.connect(func() -> void: set_mode(mm))
		mh.add_child(b)
		mode_buttons[mm] = b
	v.add_child(mh)

	# Draw style buttons.
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 12)
	for m in [[0, "DRAW, RELEASE"], [1, "LIVE"]]:   # Both modes: A swings, B dashes.
		var b := Button.new()
		b.text = m[1]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 96)
		var ss: int = m[0]
		b.pressed.connect(func() -> void: set_style(ss))
		sh.add_child(b)
		style_buttons[ss] = b
	v.add_child(sh)

	# Quality buttons.
	var qh := HBoxContainer.new()
	qh.add_theme_constant_override("separation", 8)
	var ql := Label.new()
	ql.text = "QUALITY"
	ql.add_theme_font_override("font", UIStyle.bold(1))
	ql.add_theme_font_size_override("font_size", 28)
	qh.add_child(ql)
	for m in [[-1, "AUTO"], [0, "LOW"], [1, "MED"], [2, "HIGH"]]:
		var b := Button.new()
		b.text = m[1]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 96)
		var qq: int = m[0]
		b.pressed.connect(func() -> void: set_quality(qq))
		qh.add_child(b)
		quality_buttons[qq] = b
	v.add_child(qh)

	# Walker / copy / reset row.
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 12)
	walker_btn = Button.new()
	walker_btn.text = "SPAWN WALKER"
	walker_btn.focus_mode = Control.FOCUS_NONE
	walker_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	walker_btn.custom_minimum_size = Vector2(0, 104)
	walker_btn.pressed.connect(spawn_walker)
	bh.add_child(walker_btn)
	var cb := Button.new()
	cb.text = "COPY VALUES"
	cb.focus_mode = Control.FOCUS_NONE
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cb.custom_minimum_size = Vector2(0, 104)
	cb.pressed.connect(_on_slash_copy)
	bh.add_child(cb)
	slash_reset_btn = Button.new()
	slash_reset_btn.name = "SlashReset"
	slash_reset_btn.text = "RESET"
	slash_reset_btn.focus_mode = Control.FOCUS_NONE
	slash_reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slash_reset_btn.custom_minimum_size = Vector2(0, 104)
	slash_reset_btn.pressed.connect(reset_slash)
	bh.add_child(slash_reset_btn)
	v.add_child(bh)

	# Copy box and note.
	slash_copy_box = TextEdit.new()
	slash_copy_box.editable = false
	slash_copy_box.custom_minimum_size = Vector2(0, 150)
	slash_copy_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	v.add_child(slash_copy_box)
	var note := Label.new()
	note.text = "Tap a value to put that slider back to its default. RESET puts every slider back."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	note.add_theme_font_size_override("font_size", 24)
	note.add_theme_color_override("font_color", UIStyle.MUTED)
	v.add_child(note)

	# Basic rows (row[7] = basic), then the advanced toggle and hidden box.
	v.add_child(_heading("BASIC"))
	advanced_box = VBoxContainer.new()
	advanced_box.add_theme_constant_override("separation", 4)
	for row in SlashSettings.SLIDERS:
		if row[7]:
			v.add_child(_slash_row(row))
	advanced_btn = Button.new()
	advanced_btn.name = "AdvancedToggle"
	advanced_btn.focus_mode = Control.FOCUS_NONE
	advanced_btn.custom_minimum_size = Vector2(0, 100)
	advanced_btn.pressed.connect(func() -> void: set_advanced(not advanced_open))
	v.add_child(advanced_btn)
	for row in SlashSettings.SLIDERS:
		if not row[7]:
			advanced_box.add_child(_slash_row(row))
	v.add_child(advanced_box)

	set_advanced(false)
	slash_panel.visible = false
	sync_slash()


# One slash row: name and value on top, slider, plain hint under it.
func _slash_row(row: Array) -> VBoxContainer:
	var key: String = row[0]
	var box := VBoxContainer.new()
	box.name = "Row_" + key
	box.add_theme_constant_override("separation", 0)

	# Name and value.
	var top := HBoxContainer.new()
	var l := Label.new()
	l.text = row[1]
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_override("font", UIStyle.bold(1))
	l.add_theme_font_size_override("font_size", 28)
	top.add_child(l)
	var vl := _value_button(func() -> void: reset_slash_slider(key))
	top.add_child(vl)
	box.add_child(top)

	# Slider.
	var sl2 := FSlider.new()
	sl2.custom_minimum_size = Vector2(0, 70)
	sl2.name = "Slash_" + key
	sl2.min_v = row[2]
	sl2.max_v = row[3]
	sl2.step = row[4]
	sl2.changed.connect(func(val: float) -> void: _on_slash_slider(key, val))
	box.add_child(sl2)

	# Hint and gap.
	var hint := Label.new()
	hint.text = String(row[6])
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint.add_theme_font_size_override("font_size", 24)
	hint.add_theme_color_override("font_color", UIStyle.MUTED)
	box.add_child(hint)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	box.add_child(gap)

	slash_sliders[key] = sl2
	slash_values[key] = vl
	slash_rows[key] = box
	return box


func _heading(text: String) -> Label:
	var h := Label.new()
	h.text = text
	h.add_theme_font_override("font", UIStyle.bold(2))
	h.add_theme_font_size_override("font_size", 30)
	h.add_theme_color_override("font_color", UIStyle.accent())
	return h


# Slider value as a flat button, tap = back to default.
func _value_button(on_tap: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.custom_minimum_size = Vector2(0, 52)
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(on_tap)
	return b


# ---- value text

# "22.0 m/s (default 22.0)", value with unit, default as a plain number.
static func value_text(fmt: String, val: float, def: float) -> String:
	return "%s (default %s)" % [_fmt(fmt, val), _num(fmt, def)]


static func _fmt(fmt: String, val: float) -> String:
	return fmt % (roundi(val) if fmt.contains("%d") else val)


static func _num(fmt: String, val: float) -> String:
	var re := RegEx.create_from_string("%[0-9.]*[df]")
	var m := re.search(fmt)
	var spec := m.get_string() if m != null else "%.2f"
	var pre := fmt.substr(0, fmt.find("%")) if fmt.find("%") > 0 else ""
	return pre + (spec % (roundi(val) if spec.ends_with("d") else val))


# Changed values get the accent colour, the rest muted.
static func _style_value(b: Button, changed: bool) -> void:
	var c := UIStyle.accent() if changed else UIStyle.MUTED
	for k in [
		"font_color", "font_hover_color", "font_pressed_color",
		"font_focus_color", "font_hover_pressed_color"
	]:
		b.add_theme_color_override(k, c)


# ---- slash actions

func set_advanced(on: bool) -> void:
	advanced_open = on
	advanced_box.visible = on
	advanced_btn.text = ("HIDE ADVANCED" if on else "ADVANCED (%d more)" % advanced_box.get_child_count())


# Every slash slider back to the start value (mode, style, quality stay).
func reset_slash() -> void:
	for row in SlashSettings.SLIDERS:
		slasher.settings.set(row[0], slasher.defaults.get(row[0]))
	sync_slash()


func reset_slash_slider(key: String) -> void:
	slasher.settings.set(key, slasher.defaults.get(key))
	sync_slash()


# Every camera slider back to the start value.
func reset_camera() -> void:
	for row in ROWS:
		_on_slider(row[0], cam_defaults[row[0]])


func reset_cam_slider(key: String) -> void:
	_on_slider(key, cam_defaults[key])


func set_slash_open(on: bool) -> void:
	slash_panel.visible = on
	slash_toggle.text = "CLOSE" if on else "SLASH"
	if on and panel.visible:
		set_open(false)
	sync_slash()


func set_mode(m: int) -> void:
	slasher.set_mode(m)
	if stick != null:
		stick.set_enabled(m == 0)
	sync_slash()


func set_style(st: int) -> void:
	slasher.set_style(st)
	sync_slash()


# -1 = auto (from fps), 0 / 1 / 2 = low / med / high
func set_quality(q: int) -> void:
	if quality != null:
		if q < 0:
			quality.choose(Quality.tier, true)
		else:
			quality.choose(q, false)
	sync_slash()


func spawn_walker() -> void:
	if spawner != null and slasher != null and slasher.player != null:
		spawner.spawn_walker(slasher.player.global_position)


func _on_slash_slider(key: String, val: float) -> void:
	slasher.settings.set(key, val)
	sync_slash()


func sync_slash() -> void:
	if slasher == null:
		return
	var st := slasher.settings

	# Sliders and value buttons.
	for row in SlashSettings.SLIDERS:
		var key: String = row[0]
		var val: float = st.get(key)
		(slash_sliders[key] as FSlider).set_value_silent(val)
		var def: float = slasher.defaults.get(key)
		var vb := slash_values[key] as Button
		vb.text = value_text(row[5], val, def)
		_style_value(vb, absf(val - def) > float(row[4]) * 0.5)

	# Toggle buttons.
	for m in mode_buttons:
		(mode_buttons[m] as Button).button_pressed = (m == st.mode)
	for m in style_buttons:
		(style_buttons[m] as Button).button_pressed = (m == st.draw_style)
	for m in quality_buttons:
		(quality_buttons[m] as Button).button_pressed = (
			(m == -1 and Quality.auto) or (m == Quality.tier and not Quality.auto)
		)

	slash_last_copy = st.copy_text()
	slash_copy_box.text = slash_last_copy


func _on_slash_copy() -> void:
	slash_last_copy = slasher.settings.copy_text()
	slash_copy_box.text = slash_last_copy
	_to_clipboard(slash_last_copy)
	slash_copy_box.select_all()


# ---- camera actions

func _on_slider(key: String, val: float) -> void:
	if key == "outline_width":
		Looks.set_outline_width(val)
	elif key == "sun_height":
		JunkTheme.get_default().sun_elevation = val  # Runtime only, not saved.
		if on_look_changed.is_valid():
			on_look_changed.call()
	elif key == "ground_var":
		Looks.set_ground_variation(val)
	elif key == "shadow_soft":
		JunkTheme.get_default().shadow_blur = val   # Runtime only, survives OUTLINE ON/OFF.
		if sun != null:
			sun.shadow_blur = val
	else:
		rig.settings.set(key, val)
		rig.apply()
	sync()


func _value(key: String) -> float:
	if key == "outline_width":
		return Looks.outline_width()
	if key == "sun_height":
		return JunkTheme.get_default().sun_elevation
	if key == "ground_var":
		return Looks.ground_variation()
	if key == "shadow_soft":
		return sun.shadow_blur if sun != null else JunkTheme.get_default().shadow_blur
	return float(rig.settings.get(key))


func apply_preset(pname: String) -> void:
	rig.apply_preset(pname)
	sync()


func set_outline(on: bool) -> void:
	Looks.set_outline(on)
	if on_look_changed.is_valid():
		on_look_changed.call()
	sync()


func sync() -> void:
	for row in ROWS:
		var key: String = row[0]
		var val := _value(key)
		(sliders[key] as FSlider).set_value_silent(val)
		var def: float = cam_defaults.get(key, val)
		var vb := values[key] as Button
		vb.text = value_text(row[5], val, def)
		_style_value(vb, absf(val - def) > float(row[4]) * 0.5)
	outline_btn.text = "OUTLINE ON" if Looks.outline_on else "OUTLINE OFF"
	last_copy = copy_values_text()
	copy_box.text = last_copy


func copy_values_text() -> String:
	return (
		rig.copy_text()
		+ (" outline=on" if Looks.outline_on else " outline=off")
		+ " width=%.3f shadow=%.1f sun=%d ground=%.2f" % [
			Looks.outline_width(), _value("shadow_soft"), roundi(_value("sun_height")), _value("ground_var")
		]
	)


func _on_copy() -> void:
	last_copy = copy_values_text()
	copy_box.text = last_copy
	var ok := _to_clipboard(last_copy)
	copy_note.text = (
		"Copied. Paste it to us (it is also in the box above)." if ok
		else "Select the text in the box above and copy it (Ctrl+C)."
	)
	copy_box.select_all()


# ---- clipboard + fps

static func _to_clipboard(text: String) -> bool:
	# Web build, only works on a secure page.
	if OS.has_feature("web"):
		var ok = JavaScriptBridge.eval(
			"!!(window.isSecureContext && navigator.clipboard && navigator.clipboard.writeText)", true
		)
		if ok == true:
			JavaScriptBridge.eval(
				"navigator.clipboard.writeText(%s).catch(function(){})" % JSON.stringify(text), true
			)
			return true
		return false

	if DisplayServer.get_name() == "headless":
		return false
	DisplayServer.clipboard_set(text)
	return true


func _process(delta: float) -> void:
	_fps_t -= delta
	if _fps_t > 0.0 or panel == null or not panel.visible:
		return
	_fps_t = 0.5  # Refresh twice a second.
	var dc := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	var prims := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	)
	fps_label.text = "FPS %d   draw calls %d   triangles %dk   %s x%.2f" % [
		Engine.get_frames_per_second(), dc, prims / 1000, Quality.label(), Quality.scale
	]
