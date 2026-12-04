extends Control

const FONT_BOLD = "res://art/fonts/ui_bold.ttf"
const BG = Color(0.06, 0.055, 0.06)
const DIM = Color(0.55, 0.52, 0.50)
const ACCENT = Color(0.98, 0.72, 0.30)   # warm amber, matches junkyard vibe


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = BG
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 24)
	center.add_child(vbox)

	_title(vbox, "SCRAPLINE 3D", 72)
	_gap(vbox, 48)
	_btn(vbox, "PLAY", "res://scenes/main.tscn")
	var run := Progress.peek_caption()
	if run != "":
		_caption(vbox, run)
	_gap(vbox, 16)
	_btn(vbox, "POWERS LAB", "res://scenes/main2.tscn")
	_caption(vbox, "powers & combos, work in progress")
	_gap(vbox, 16)
	_btn(vbox, "FOUNDRY", "res://scenes/main3.tscn")
	_caption(vbox, "new map, watch out for the molten pools")
	_gap(vbox, 16)
	_btn(vbox, "PLAYGROUND", "res://scenes/main4.tscn")
	_caption(vbox, "blank arena, spawn robots and try every power")


func _title(parent: Control, text: String, size: int) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", load(FONT_BOLD))
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", ACCENT)
	parent.add_child(lbl)


func _btn(parent: Control, text: String, scene: String) -> void:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(380, 90)
	btn.add_theme_font_override("font", load(FONT_BOLD))
	btn.add_theme_font_size_override("font_size", 36)
	btn.pressed.connect(func() -> void:
		Sfx.play(self, "tap", 0.0)
		get_tree().change_scene_to_file(scene))
	parent.add_child(btn)


func _caption(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.add_theme_color_override("font_color", DIM)
	parent.add_child(lbl)


func _gap(parent: Control, h: int) -> void:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, h)
	parent.add_child(s)
