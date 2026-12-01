class_name PowerTuning
extends Node
# POWERS toggle next to SLASH and CAMERA: live sliders for every power's cooldown and its main number.
# Built like the SLASH panel (same look, tap a value to reset it, COPY VALUES for pasting back)

# power node name -> [property, row name, min, max, step, value format]
const STATS := {
	"TimeStop": ["duration", "FREEZE TIME", 1.0, 8.0, 0.5, "%.1f s"],
	"ShadowStep": ["reach", "BLINK REACH", 3.0, 16.0, 0.5, "%.1f m"],
	"BlackHole": ["kill_radius", "KILL RADIUS", 0.5, 5.0, 0.1, "%.1f m"],
	"GroundSlam": ["radius", "RADIUS", 2.0, 12.0, 0.5, "%.1f m"],
	"ChainLightning": ["max_chains", "JUMPS", 1.0, 10.0, 1.0, "%d"],
	"Berserker": ["duration", "RAGE TIME", 2.0, 15.0, 0.5, "%.1f s"],
	"WarpStrike": ["reach", "WARP REACH", 5.0, 40.0, 1.0, "%.0f m"],
	"VoidPull": ["kill_radius", "SHATTER RADIUS", 0.5, 5.0, 0.1, "%.1f m"],
	"Shield": ["duration", "SHIELD TIME", 1.0, 10.0, 0.5, "%.1f s"],
}
const CD_ROW := ["cooldown_time", "COOLDOWN", 1.0, 30.0, 0.5, "%.1f s"]

# preset -> [cooldown multiplier, main number multiplier], both applied to the defaults
const PRESETS := {
	"WEAK": [1.6, 0.7],
	"CRAZY": [0.25, 1.6],
}

# the systems around the powers: node name under Powers -> [heading, rows]
const SYSTEMS := {
	"Overdrive": ["OVERDRIVE", [
		["kills_to_fill", "KILLS TO FILL", 2.0, 20.0, 1.0, "%d"],
		["duration", "OVERDRIVE TIME", 2.0, 15.0, 0.5, "%.1f s"],
	]],
	"CooldownOrbs": ["COOLDOWN ORBS", [
		["spawn_every", "SPAWN EVERY", 5.0, 60.0, 1.0, "%.0f s"],
		["cut_fraction", "COOLDOWN CUT", 0.1, 1.0, 0.05, "%.2f"],
		["max_orbs", "MAX ORBS", 0.0, 6.0, 1.0, "%d"],
		["magnet_radius", "MAGNET", 0.0, 8.0, 0.5, "%.1f m"],
	]],
	"SandboxTools": ["SANDBOX (E SPAWN)", [
		["spawn_count", "ROBOTS PER E", 1.0, 12.0, 1.0, "%d"],
		["ring_radius", "RING SIZE", 2.0, 10.0, 0.5, "%.1f m"],
		["max_walkers", "MAX ROBOTS", 4.0, 30.0, 1.0, "%d"],
	]],
	"RushMode": ["RUSH (T)", [
		["length", "LENGTH", 10.0, 120.0, 5.0, "%.0f s"],
		["spawn_every", "WAVE EVERY", 0.5, 6.0, 0.25, "%.2f s"],
		["per_spawn", "ROBOTS PER WAVE", 1.0, 8.0, 1.0, "%d"],
	]],
}

## remember SHOW and BUTTON SIZE between sessions (phone layout); tests turn this off
@export var keep_layout := true
const SAVE_PATH := "user://powers_sandbox.cfg"   # shared with RushMode's best score

var _toggle: Button = null
var _panel: PanelContainer = null
var _copy_box: TextEdit = null
var _built := false
var _loading := false

# one entry per slider: {power (or system node), prop, fmt, default, slider, value}
var _rows: Array[Dictionary] = []

# TOOLS switches: [CheckButton, Callable that reads the current state], refreshed when the panel opens
# (the keyboard keys can change the same states while the panel is closed)
var _tool_switches: Array = []


func _process(_d: float) -> void:
	if _built:
		return
	var scene := Power.scene_of(self)
	if scene == null or scene.get("boot_done") != true:
		return
	var layer := scene.get_node_or_null("HUD/Controls") as CanvasLayer
	if layer == null:
		return
	_built = true
	var saved := _read_layout()
	# hidden powers first, so the SHOW switches are built in the right state
	for node_name in saved.get("hidden", []):
		var p := get_parent().get_node_or_null(String(node_name)) as Power
		if p != null:
			p.enabled = false
	(get_parent() as PowerBar).relayout()
	_build(layer)
	# button size after, so its slider default (and RESET) stays the code default
	if saved.has("button_scale"):
		_loading = true
		for e in _rows:
			if e["prop"] == "button_scale":
				_apply(e, float(saved["button_scale"]))
		_loading = false


func _read_layout() -> Dictionary:
	var out := {}
	if not keep_layout:
		return out
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return out
	out["hidden"] = cfg.get_value("layout", "hidden", [])
	if cfg.has_section_key("layout", "button_scale"):
		out["button_scale"] = cfg.get_value("layout", "button_scale")
	return out


func _save_layout() -> void:
	if not keep_layout or _loading:
		return
	var hidden := []
	for c in get_parent().get_children():
		if c is Power and not (c as Power).enabled:
			hidden.append(String(c.name))
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)   # keep the rush best score and anything else in the file
	cfg.set_value("layout", "hidden", hidden)
	cfg.set_value("layout", "button_scale", (get_parent() as PowerBar).button_scale)
	cfg.save(SAVE_PATH)


func _build(layer: CanvasLayer) -> void:
	var top := UIStyle.top_inset(layer.get_viewport().get_visible_rect().size)

	# toggle, sits left of SLASH (CAMERA 230 wide, SLASH 200 wide, 16 gaps, 24 margin)
	_toggle = Button.new()
	_toggle.name = "PowersToggle"
	_toggle.text = "POWERS"
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.anchor_left = 1.0
	_toggle.anchor_right = 1.0
	_toggle.offset_left = -24 - 230 - 16 - 200 - 16 - 200
	_toggle.offset_right = -24 - 230 - 16 - 200 - 16
	_toggle.offset_top = top
	_toggle.offset_bottom = top + 112
	_toggle.pressed.connect(func() -> void: set_open(not _panel.visible))
	layer.add_child(_toggle)

	# panel, same box as the SLASH one
	_panel = PanelContainer.new()
	_panel.name = "PowersPanel"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.045, 0.045, 0.86)
	sb.set_corner_radius_all(26)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 16
	sb.content_margin_bottom = 18
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.anchor_right = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 24
	_panel.offset_right = -24
	_panel.offset_top = top + 112 + 14
	_panel.offset_bottom = -160
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(_panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	scroll.add_child(v)

	# copy / reset row + copy box
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 12)
	bh.add_child(_wide_button("COPY VALUES", _on_copy))
	bh.add_child(_wide_button("RESET", reset_all))
	v.add_child(bh)

	# quick presets: scale every power at once to feel the extremes (NORMAL = RESET)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 12)
	ph.add_child(_wide_button("WEAK", apply_preset.bind(PRESETS["WEAK"])))
	ph.add_child(_wide_button("NORMAL", reset_all))
	ph.add_child(_wide_button("CRAZY", apply_preset.bind(PRESETS["CRAZY"])))
	v.add_child(ph)
	_copy_box = TextEdit.new()
	_copy_box.editable = false
	_copy_box.custom_minimum_size = Vector2(0, 150)
	_copy_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	v.add_child(_copy_box)

	_tools_section(v)

	# one block per power: heading, cooldown row, main number row
	for c in get_parent().get_children():
		if not (c is Power):
			continue
		var p := c as Power
		v.add_child(_heading("%s   %s" % [p.label, p.description]))
		v.add_child(_show_switch(p))
		v.add_child(_row(p, CD_ROW))
		if STATS.has(String(p.name)):
			v.add_child(_row(p, STATS[String(p.name)]))

	# button size for phones: the grid is 72 px buttons by default, try bigger on a real device
	v.add_child(_heading("BUTTONS"))
	v.add_child(_row(get_parent(), ["button_scale", "BUTTON SIZE", 0.6, 2.2, 0.05, "x%.2f"]))

	for node_name in SYSTEMS:
		var n := get_parent().get_node_or_null(String(node_name))
		if n == null:
			continue
		v.add_child(_heading(SYSTEMS[node_name][0]))
		for spec in SYSTEMS[node_name][1]:
			v.add_child(_row(n, spec))

	_panel.visible = false

	# touches on the toggle or panel never swing the blade or move the stick
	var bar := get_parent() as PowerBar
	if bar != null:
		bar.add_blocker(_toggle)
		bar.add_blocker(_panel)

	# opening CAMERA or SLASH closes this one, and the other way round (see set_open)
	var dbg := Power.scene_of(self).get_node_or_null("HUD/Controls/DebugPanel") as DebugPanel
	if dbg != null:
		if dbg.toggle != null:
			dbg.toggle.pressed.connect(func() -> void: set_open(false))
		if dbg.slash_toggle != null:
			dbg.slash_toggle.pressed.connect(func() -> void: set_open(false))


func set_open(on: bool) -> void:
	if _panel == null:
		return
	_panel.visible = on
	if on:
		var dbg := Power.scene_of(self).get_node_or_null("HUD/Controls/DebugPanel") as DebugPanel
		if dbg != null:
			dbg.set_open(false)
			dbg.set_slash_open(false)
		_sync()
		for entry in _tool_switches:
			(entry[0] as CheckButton).set_pressed_no_signal((entry[1] as Callable).call())


# the sandbox keys as buttons and switches, so a phone (no keyboard) can use them too
func _tools_section(v: VBoxContainer) -> void:
	var tools := get_parent().get_node_or_null("SandboxTools") as SandboxTools
	var rush := get_parent().get_node_or_null("RushMode") as RushMode
	var cc := get_parent().get_node_or_null("ComboChallenge") as ComboChallenge
	if tools == null:
		return
	v.add_child(_heading("TOOLS"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(_wide_button("SPAWN", tools.spawn_ring))
	row.add_child(_wide_button("CLEAR", tools.clear_yard))
	row.add_child(_wide_button("RESET CD", tools.reset_cooldowns))
	if rush != null:
		# RUSH closes the panel so the round is not played behind it
		row.add_child(_wide_button("RUSH", func() -> void:
			set_open(false)
			if not rush._running:
				rush.start()))
	v.add_child(row)
	v.add_child(_tool_switch("FREE COOLDOWNS", tools.toggle_free_cooldowns, func() -> bool: return Power.free_cooldowns))
	v.add_child(_tool_switch("NO DAMAGE", tools.toggle_god, func() -> bool: return tools.god))
	v.add_child(_tool_switch("ROBOTS HOLD STILL", tools.toggle_hold, func() -> bool: return tools.hold))
	v.add_child(_tool_switch("SLOW MOTION", tools.toggle_slow, func() -> bool: return tools.slow))
	if cc != null:
		v.add_child(_tool_switch("COMBO CHALLENGE", cc.toggle, func() -> bool: return cc.on))
	var combos := get_parent().get_node_or_null("ComboSystem") as ComboSystem
	if combos != null:
		v.add_child(_wide_button("FORGET FOUND COMBOS", combos.reset_found))


# a switch that calls a toggle function; `state` reads the real state back, so the switch never lies
func _tool_switch(text: String, flip: Callable, state: Callable) -> CheckButton:
	var cb := CheckButton.new()
	cb.text = text
	cb.button_pressed = state.call()
	cb.focus_mode = Control.FOCUS_NONE
	cb.custom_minimum_size = Vector2(0, 64)
	cb.add_theme_font_size_override("font_size", 24)
	cb.toggled.connect(func(on: bool) -> void:
		if on != state.call():
			flip.call())
	_tool_switches.append([cb, state])
	return cb


# name + value on top, slider under it (same layout as a SLASH row); p is a power or a system node
func _row(p: Node, spec: Array) -> VBoxContainer:
	var prop: String = spec[0]
	var start: float = float(p.get(prop))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)

	var head := HBoxContainer.new()
	var l := Label.new()
	l.text = spec[1]
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_override("font", UIStyle.bold(1))
	l.add_theme_font_size_override("font_size", 28)
	head.add_child(l)
	var val := Button.new()
	val.flat = true
	val.focus_mode = Control.FOCUS_NONE
	val.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.custom_minimum_size = Vector2(0, 52)
	val.add_theme_font_size_override("font_size", 26)
	head.add_child(val)
	box.add_child(head)

	var sl := FSlider.new()
	sl.custom_minimum_size = Vector2(0, 70)
	sl.min_v = spec[2]
	sl.max_v = spec[3]
	sl.step = spec[4]
	box.add_child(sl)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	box.add_child(gap)

	var entry := {"power": p, "prop": prop, "fmt": spec[5], "default": start, "slider": sl, "value": val}
	_rows.append(entry)
	sl.changed.connect(func(x: float) -> void: _apply(entry, x))
	val.pressed.connect(func() -> void: _apply(entry, entry["default"]))
	return box


func _apply(entry: Dictionary, x: float) -> void:
	var p: Node = entry["power"]
	var prop: String = entry["prop"]
	# max_chains is a whole number, everything else is a float
	if typeof(p.get(prop)) == TYPE_INT:
		p.set(prop, roundi(x))
	else:
		p.set(prop, x)
	_sync_row(entry)
	if prop in ["radius", "kill_radius", "reach"]:
		_preview_ring(x)
	if prop == "button_scale":
		_save_layout()


# flat ring on the ground around hinge at the size being tuned, fades after a moment
var _ring: MeshInstance3D = null
var _ring_tw: Tween = null


func _preview_ring(r: float) -> void:
	var player := Power.scene_of(self).get_node_or_null("Player") as Node3D
	if player == null:
		return
	if _ring == null or not is_instance_valid(_ring):
		_ring = MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.96
		torus.outer_radius = 1.0
		torus.rings = 48
		_ring.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.85, 0.3, 0.8)
		_ring.material_override = mat
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		player.add_child(_ring)
		_ring.position = Vector3(0, 0.05, 0)
	# the torus has a 1 m radius, so scaling x and z by r gives a ring of radius r (flat on y)
	_ring.scale = Vector3(r, 1.0, r)
	var mat := _ring.material_override as StandardMaterial3D
	mat.albedo_color.a = 0.8
	if _ring_tw != null and _ring_tw.is_valid():
		_ring_tw.kill()
	_ring_tw = create_tween()
	_ring_tw.tween_interval(1.0)
	_ring_tw.tween_property(mat, "albedo_color:a", 0.0, 0.4)


func reset_all() -> void:
	for entry in _rows:
		_apply(entry, entry["default"])


# scales every power row from its default (system rows like overdrive stay as they are);
# values are clamped to each slider's range
func apply_preset(mult: Array) -> void:
	for entry in _rows:
		if not (entry["power"] is Power):
			continue
		var k: float = mult[0] if entry["prop"] == "cooldown_time" else mult[1]
		var sl := entry["slider"] as FSlider
		_apply(entry, clampf(float(entry["default"]) * k, sl.min_v, sl.max_v))


func _sync() -> void:
	for entry in _rows:
		_sync_row(entry)


# slider + value text follow the power (levels and MAX bonuses change these too)
func _sync_row(entry: Dictionary) -> void:
	var p: Node = entry["power"]
	var now := float(p.get(entry["prop"]))
	(entry["slider"] as FSlider).set_value_silent(now)
	var b := entry["value"] as Button
	b.text = DebugPanel.value_text(entry["fmt"], now, entry["default"])
	DebugPanel._style_value(b, not is_equal_approx(now, entry["default"]))


func _on_copy() -> void:
	var lines: Array[String] = []
	for entry in _rows:
		var p: Node = entry["power"]
		lines.append("%s.%s = %s" % [p.name, entry["prop"], str(p.get(entry["prop"]))])
	_copy_box.text = "\n".join(lines)
	DisplayServer.clipboard_set(_copy_box.text)


# SHOW on / off: a hidden power has no button and no key, and the grid shrinks (fewer rows)
func _show_switch(p: Power) -> CheckButton:
	var cb := CheckButton.new()
	cb.text = "SHOW ON SCREEN"
	cb.button_pressed = p.enabled
	cb.focus_mode = Control.FOCUS_NONE
	cb.custom_minimum_size = Vector2(0, 64)
	cb.add_theme_font_size_override("font_size", 24)
	cb.toggled.connect(func(on: bool) -> void:
		p.enabled = on
		var bar := get_parent() as PowerBar
		if bar != null:
			bar.relayout()
		_save_layout())
	return cb


func _heading(text: String) -> Label:
	var h := Label.new()
	h.text = text
	h.autowrap_mode = TextServer.AUTOWRAP_WORD
	h.add_theme_font_override("font", UIStyle.bold(2))
	h.add_theme_font_size_override("font_size", 28)
	h.add_theme_color_override("font_color", UIStyle.accent())
	return h


func _wide_button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 104)
	b.pressed.connect(on_press)
	return b
