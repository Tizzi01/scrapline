class_name PowerBar
extends Node
# manages all child Power nodes:
#   keys 1-9 and 0, a button grid bottom-left (cooldown fill, seconds left, ready flash),
#   "NO TARGET" feedback, gold pulse during overdrive, and the touch blockers so tapping
#   a button never also swings the blade

signal layout_changed   # the grid moved or resized (overdrive meter follows it)

const COLS := 3
const BTN_W := 72.0
const BTN_H := 70.0
const GAP := 4.0

@export var player_path: NodePath
## button size multiplier, live from the POWERS panel (the grid grows up and right from its corner)
@export var button_scale := 1.0:
	set(v):
		button_scale = clampf(v, 0.5, 3.0)
		_apply_scale()

var grid_height := 0.0   # px from the screen bottom to the top of the button grid, for ui stacked above it

var _wrap: Control = null
var _grid_h_unscaled := 0.0
var _bottom_gap := 0.0

var _powers: Array[Power] = []
var _hud_ready := false
var _ctx := {}
var _was_ready: Dictionary = {}   # Power → bool, tracks prev frame state
var _was_overdrive := false


func _ready() -> void:
	for c in get_children():
		if c is Power:
			_powers.append(c)


func _process(_d: float) -> void:
	if not _hud_ready:
		_try_setup()
		return
	_update_buttons()


func _try_setup() -> void:
	var scene := Power.scene_of(self)
	if scene == null or scene.get("boot_done") != true:
		return
	_hud_ready = true
	_build_ctx()
	_inject_buttons()


func _build_ctx() -> void:
	var scene := Power.scene_of(self)
	_ctx = {
		"player": get_node_or_null(player_path) as Player,
		"spawner": scene.get_node_or_null("Dummies") as DummySpawner,
		"slasher": scene.get_node_or_null("Slash") as Slasher,
		"juice": scene.get_node_or_null("Slash/Juice") as Juice,
		"scene": scene,
	}


func _inject_buttons() -> void:
	var scene := Power.scene_of(self)
	var hud := scene.get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return

	var total_w := float(COLS) * BTN_W + float(COLS - 1) * GAP

	# sit just above the joystick (it owns the bottom-left corner): overlapping it meant a thumb
	# landing on a button never grabbed the stick
	var bottom_gap := 20.0
	var stick := layer.get_node_or_null("Stick") as FloatStick
	if stick != null:
		var vp_h := layer.get_viewport().get_visible_rect().size.y
		var stick_top := stick.base_center().y - stick.radius_px()
		bottom_gap = maxf(20.0, vp_h - stick_top + 24.0)
	_bottom_gap = bottom_gap

	# container anchored to bottom-left, grows upward (its height is set in relayout)
	var wrap := Control.new()
	wrap.name = "PowerButtons"
	wrap.anchor_left = 0.0
	wrap.anchor_top = 1.0
	wrap.anchor_right = 0.0
	wrap.anchor_bottom = 1.0
	wrap.grow_horizontal = Control.GROW_DIRECTION_END
	wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	wrap.offset_left = 10.0
	wrap.offset_right = total_w + 10.0
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(wrap)
	add_blocker(wrap)   # tapping a power must not also swing the blade
	_wrap = wrap

	var grid := GridContainer.new()
	grid.name = "Grid"
	grid.columns = COLS
	grid.set_anchors_preset(Control.PRESET_TOP_LEFT)
	grid.add_theme_constant_override("h_separation", int(GAP))
	grid.add_theme_constant_override("v_separation", int(GAP))
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(grid)

	for p in _powers:
		var btn := _make_btn(p, BTN_W, BTN_H)
		p.btn = btn
		grid.add_child(btn)
		p.refused.connect(_on_refused.bind(p))

	relayout()


# show only the enabled powers and size the grid to them (call after changing Power.enabled);
# the grid keeps its bottom just above the joystick, so fewer powers means fewer rows going up
func relayout() -> void:
	if _wrap == null:
		return
	var shown := 0
	for p in _powers:
		if p.btn != null:
			p.btn.visible = p.enabled
		if p.enabled:
			shown += 1
	var rows := maxi(1, ceili(float(shown) / float(COLS)))
	_grid_h_unscaled = float(rows) * BTN_H + float(rows - 1) * GAP
	_wrap.offset_top = -(_grid_h_unscaled + _bottom_gap)
	_wrap.offset_bottom = -_bottom_gap
	_apply_scale()


# scale the whole grid from its bottom-left corner: the bottom stays just above the joystick
func _apply_scale() -> void:
	if _wrap == null:
		return
	_wrap.pivot_offset = Vector2(0.0, _grid_h_unscaled)
	_wrap.scale = Vector2.ONE * button_scale
	grid_height = _grid_h_unscaled * button_scale + _bottom_gap
	layout_changed.emit()


func _make_btn(p: Power, w: float = 72.0, h: float = 70.0) -> Control:
	var cnt := Control.new()
	cnt.name = "Btn_" + p.name
	cnt.custom_minimum_size = Vector2(w, h)
	cnt.mouse_filter = Control.MOUSE_FILTER_STOP
	cnt.tooltip_text = p.description   # mouse hover on PC shows what the power does

	# background circle (dark, semi-transparent)
	var bg := ColorRect.new()
	bg.name = "BG"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.1, 0.07, 0.05, 0.78)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cnt.add_child(bg)

	# cooldown fill: covers from top down, shrinks as cd drains
	var fill := ColorRect.new()
	fill.name = "CDFill"
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_right = 1.0
	fill.anchor_bottom = 0.0   # height = 0 when ready, updated in _update_buttons
	fill.color = Color(0.0, 0.0, 0.0, 0.55)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cnt.add_child(fill)

	# key number
	var key_lbl := Label.new()
	key_lbl.name = "KeyLbl"
	key_lbl.text = str(p.key % 10)   # power 10 is the 0 key
	key_lbl.visible = not OS.has_feature("mobile")   # no number keys on a phone
	key_lbl.anchor_left = 0.0
	key_lbl.anchor_top = 0.0
	key_lbl.offset_left = 5.0
	key_lbl.offset_top = 2.0
	key_lbl.offset_right = 24.0
	key_lbl.offset_bottom = 20.0
	key_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85, 0.7))
	key_lbl.add_theme_font_size_override("font_size", 13)
	key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cnt.add_child(key_lbl)

	# power name
	var name_lbl := Label.new()
	name_lbl.name = "NameLbl"
	name_lbl.text = p.label
	name_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	name_lbl.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	name_lbl.add_theme_constant_override("outline_size", 6)
	name_lbl.add_theme_font_size_override("font_size", 15)
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cnt.add_child(name_lbl)

	# seconds left while cooling down (bottom-left; kill badge sits bottom-right)
	var cd_lbl := Label.new()
	cd_lbl.name = "CDLbl"
	cd_lbl.anchor_top = 1.0
	cd_lbl.anchor_bottom = 1.0
	cd_lbl.offset_left = 5.0
	cd_lbl.offset_right = 40.0
	cd_lbl.offset_top = -19.0
	cd_lbl.offset_bottom = -2.0
	cd_lbl.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))
	cd_lbl.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	cd_lbl.add_theme_constant_override("outline_size", 4)
	cd_lbl.add_theme_font_size_override("font_size", 12)
	cd_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cd_lbl.visible = false
	cnt.add_child(cd_lbl)

	# touch: tap to activate
	cnt.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			p.use(_ctx))

	return cnt


func _update_buttons() -> void:
	for p in _powers:
		if p.btn == null:
			continue
		var frac := p.cd_frac()
		var fill := p.btn.get_node_or_null("CDFill") as ColorRect
		if fill != null:
			fill.anchor_bottom = frac

		var is_ready := frac <= 0.0
		var cd_lbl := p.btn.get_node_or_null("CDLbl") as Label
		if cd_lbl != null:
			cd_lbl.visible = not is_ready
			if not is_ready:
				cd_lbl.text = "%.1f" % (frac * p.cooldown_time)

		# overdrive: every button pulses gold so it is obvious everything is free right now
		var od_bg := p.btn.get_node_or_null("BG") as ColorRect
		if od_bg != null and Power.overdrive:
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 90.0)
			od_bg.color = Color(0.1, 0.07, 0.05, 0.78).lerp(Color(0.95, 0.75, 0.2, 0.9), pulse)
		elif od_bg != null and _was_overdrive:
			od_bg.color = Color(0.1, 0.07, 0.05, 0.78)   # back to normal the frame overdrive ends

		var prev: bool = _was_ready.get(p, true)
		if is_ready and not prev:
			var bg := p.btn.get_node_or_null("BG") as ColorRect
			if bg != null:
				var tw := create_tween()
				tw.tween_property(bg, "color", Color(0.95, 0.9, 0.4, 0.95), 0.1)
				tw.tween_property(bg, "color", Color(0.1, 0.07, 0.05, 0.78), 0.35)
		_was_ready[p] = is_ready
	_was_overdrive = Power.overdrive


# touches that start on `c` never draw a slash or grab the move stick
# (SlashInput reads touches in _input, before buttons get them; same list the debug panels use)
func add_blocker(c: Control) -> void:
	var scene := Power.scene_of(self)
	for path in ["HUD/Controls/SlashInput", "HUD/Controls/Stick"]:
		var n := scene.get_node_or_null(path)
		if n != null and n.get("blockers") is Array:
			(n.get("blockers") as Array).append(c)


# pressed with nothing in range: red flash and a short "NO TARGET" so it does not feel broken
func _on_refused(p: Power) -> void:
	if p.btn == null:
		return
	var bg := p.btn.get_node_or_null("BG") as ColorRect
	if bg != null:
		var tw := create_tween()
		tw.tween_property(bg, "color", Color(0.8, 0.15, 0.1, 0.9), 0.06)
		tw.tween_property(bg, "color", Color(0.1, 0.07, 0.05, 0.78), 0.3)
	var name_lbl := p.btn.get_node_or_null("NameLbl") as Label
	if name_lbl != null and name_lbl.text == p.label:
		name_lbl.text = "NO\nTARGET"
		get_tree().create_timer(0.6, true, false, true).timeout.connect(_restore_label.bind(name_lbl, p.label))


# untyped on purpose: the label may be freed by the time the timer fires (scene change)
func _restore_label(lbl, text: String) -> void:
	if is_instance_valid(lbl):
		(lbl as Label).text = text


# power key 1-9 maps to the number row, power key 10 maps to 0
static func keycode_for(power_key: int) -> Key:
	if power_key == 10:
		return KEY_0
	return (KEY_1 + power_key - 1) as Key


func _unhandled_input(ev: InputEvent) -> void:
	if not _hud_ready:
		return
	if ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
		var k := (ev as InputEventKey).keycode
		for p in _powers:
			if k == keycode_for(p.key):
				p.use(_ctx)
				get_viewport().set_input_as_handled()
				return
