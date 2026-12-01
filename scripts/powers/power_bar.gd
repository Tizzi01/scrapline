class_name PowerBar
extends Node
# manages all child Power nodes: keyboard 1-9, round hud buttons bottom-left, cooldown fill

@export var player_path: NodePath

var _powers: Array[Power] = []
var _hud_ready := false
var _ctx := {}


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
	var scene := get_tree().current_scene
	if scene == null or scene.get("boot_done") != true:
		return
	_hud_ready = true
	_build_ctx()
	_inject_buttons()


func _build_ctx() -> void:
	var scene := get_tree().current_scene
	_ctx = {
		"player": get_node_or_null(player_path) as Player,
		"spawner": scene.get_node_or_null("Dummies") as DummySpawner,
		"slasher": scene.get_node_or_null("Slash") as Slasher,
		"juice": scene.get_node_or_null("Slash/Juice") as Juice,
		"scene": scene,
	}


func _inject_buttons() -> void:
	var scene := get_tree().current_scene
	var hud := scene.get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return

	# container anchored to bottom-left, stacks upward
	var wrap := Control.new()
	wrap.name = "PowerButtons"
	wrap.anchor_left = 0.0
	wrap.anchor_top = 1.0
	wrap.anchor_right = 0.0
	wrap.anchor_bottom = 1.0
	wrap.grow_horizontal = Control.GROW_DIRECTION_END
	wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	wrap.offset_left = 10.0
	wrap.offset_top = -20.0 - float(_powers.size()) * 86.0
	wrap.offset_right = 86.0
	wrap.offset_bottom = -20.0
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(wrap)

	var box := VBoxContainer.new()
	box.name = "VBox"
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(box)

	for p in _powers:
		var btn := _make_btn(p)
		p.btn = btn
		box.add_child(btn)


func _make_btn(p: Power) -> Control:
	var cnt := Control.new()
	cnt.name = "Btn_" + p.name
	cnt.custom_minimum_size = Vector2(76.0, 82.0)
	cnt.mouse_filter = Control.MOUSE_FILTER_STOP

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
	key_lbl.text = str(p.key)
	key_lbl.anchor_left = 0.0
	key_lbl.anchor_top = 0.0
	key_lbl.offset_left = 5.0
	key_lbl.offset_top = 2.0
	key_lbl.offset_right = 24.0
	key_lbl.offset_bottom = 20.0
	key_lbl.theme_override_colors = {}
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

	# touch: tap to activate
	cnt.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			p.use(_ctx))

	return cnt


func _update_buttons() -> void:
	for p in _powers:
		if p.btn == null:
			continue
		var fill := p.btn.get_node_or_null("CDFill") as ColorRect
		if fill != null:
			# anchor_bottom drives height: 0 = ready, 1 = full cooldown
			fill.anchor_bottom = p.cd_frac()


# keyboard 1-9
func _unhandled_input(ev: InputEvent) -> void:
	if not _hud_ready:
		return
	if ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
		var k := (ev as InputEventKey).keycode
		for p in _powers:
			if k == KEY_1 + p.key - 1:
				p.use(_ctx)
				get_viewport().set_input_as_handled()
				return
