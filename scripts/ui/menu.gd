extends Control
# the lobby

const SCENES := {
	"CHAPTERS": "",
	"JUNKYARD": "res://scenes/main.tscn",
	"FOUNDRY": "res://scenes/main3.tscn",
	"POWERS LAB": "res://scenes/main2.tscn",
	"PLAYGROUND": "res://scenes/main4.tscn",
}
const COVER := [
	["car_shell", Vector3(2.6, 0, -0.8), 2.3],
	["tire_stack", Vector3(-3.2, 0, 0.2), 0.4],
	["barrel", Vector3(-1.3, 0, 0.8), 1.1],
	["crate", Vector3(0.4, 0, 0.9), 0.3],
	["scrap_pile", Vector3(-5.2, 0, -0.6), 0.9],
]

var hero: Node3D
var view: SubViewportContainer
var title: Label
var run_lbl: Label
var scrap_lbl: Label
var toast: Label
var bottom: VBoxContainer
var play_panel: Control
var shop_panel: Control
var chapters_panel: Control
var _t := 0.0
var slot := 0
var slot_lbl: Label
var prev_btn: Button
var next_btn: Button
var blade: Node3D
var gun: Node3D
var _swipe_x := -1.0
var _dark := StandardMaterial3D.new()
var katana_btn: Button
var levels_panel: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIStyle.gui_theme()
	_build_bg()
	_build_hero()
	_build_top()
	_build_bottom()
	_build_slot()
	play_panel = _panel("PlayPanel", "WHERE TO", SCENES.keys(), _go)
	shop_panel = _panel("ShopPanel", "SHOP   %d SCRAP" % Wallet.balance(), ["BIG SWORD   soon", "BIG GUN   soon", "KATANA SKINS   soon", "PLAYER SKINS   soon", "NEW POWERS   soon"], _soon)
	chapters_panel = _chapters()
	katana_btn = _button(shop_panel.get_node("Box"), "Katana", "", 32)
	katana_btn.custom_minimum_size = Vector2(560, 100)
	katana_btn.pressed.connect(_buy)
	shop_panel.get_node("Box").move_child(katana_btn, 1)
	_refresh_shop()
	resized.connect(_layout)
	_layout()


func _process(dt: float) -> void:
	_t += dt
	if hero != null:
		hero.rotation.y = PI + sin(_t * 0.5) * 0.45


func _build_bg() -> void:
	var bg := ColorRect.new()
	bg.name = "Bg"
	bg.color = UIStyle.BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)


func _build_hero() -> void:
	view = SubViewportContainer.new()
	view.name = "HeroView"
	view.stretch = true
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	var vp := SubViewport.new()
	vp.name = "View"
	vp.transparent_bg = true
	vp.own_world_3d = true
	view.add_child(vp)
	var world := Node3D.new()
	world.name = "World"
	vp.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.47, 0.5)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.3
	world.add_child(sun)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.3
	cm.bottom_radius = 1.3
	cm.height = 0.04
	disc.mesh = cm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = UIStyle.accent().darkened(0.55)
	disc.material_override = dm
	world.add_child(disc)
	hero = load("res://scenes/models/hinge.tscn").instantiate()
	world.add_child(hero)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.4, 3.8)
	cam.fov = 36
	world.add_child(cam)
	cam.look_at(Vector3(0, 0.95, 0))


func _build_top() -> void:
	title = _label("Title", "SCRAPLINE", 60, UIStyle.INK)
	title.add_theme_font_override("font", UIStyle.bold(10))
	ScrapLook.plate(title, 4.0, 7.0, Color(0.3, 0.27, 0.25))
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.04))
	run_lbl = _label("Run", Progress.peek_caption(), 24, UIStyle.MUTED)
	scrap_lbl = _label("Scrap", "%d SCRAP" % Wallet.balance(), 30, UIStyle.accent())
	var pill := StyleBoxFlat.new()
	pill.draw_center = false
	pill.set_corner_radius_all(24)
	pill.content_margin_left = 22
	pill.content_margin_right = 22
	pill.content_margin_top = 10
	pill.content_margin_bottom = 10
	scrap_lbl.add_theme_stylebox_override("normal", pill)
	ScrapLook.plate(scrap_lbl, 9.0, 3.0)
	toast = _label("Toast", "", 34, UIStyle.INK)
	toast.modulate.a = 0.0


func _label(n: String, text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.name = n
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", UIStyle.bold(2))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _build_bottom() -> void:
	bottom = VBoxContainer.new()
	bottom.name = "Bottom"
	bottom.add_theme_constant_override("separation", 26)
	add_child(bottom)
	var play := _button(bottom, "Play", "PLAY", 52, 5.0, UIStyle.accent().darkened(0.35))
	play.custom_minimum_size = Vector2(0, 150)
	play.add_theme_color_override("font_color", UIStyle.BG)
	play.add_theme_color_override("font_hover_color", UIStyle.BG)
	play.add_theme_color_override("font_pressed_color", UIStyle.BG)
	play.pressed.connect(_show.bind("PlayPanel"))
	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override("separation", 20)
	bottom.add_child(row)
	for n in ["SHOP", "SKINS", "POWERS"]:
		var b := _button(row, n.capitalize(), n, 28)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 96)
		b.pressed.connect(_show.bind("ShopPanel") if n == "SHOP" else _soon.bind(n))


func _button(parent: Control, n: String, text: String, size: int, plates := 4.0, tint := Color(0.46, 0.42, 0.38)) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	ScrapLook.button(b, float(parent.get_child_count()), plates, tint)
	return b


func _panel(n: String, heading: String, rows: Array, on_pick: Callable) -> Control:
	var dim := ColorRect.new()
	dim.name = n
	dim.color = Color(0, 0, 0, 0.74)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.visible = false
	add_child(dim)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", 20)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	dim.add_child(box)
	var h := _label("Head", heading, 46, UIStyle.INK)
	h.reparent(box, false)
	for r in rows:
		var b := _button(box, str(r).capitalize(), str(r), 32)
		b.custom_minimum_size = Vector2(560, 100)
		b.pressed.connect(on_pick.bind(str(r)))
	var back := _button(box, "Back", "BACK", 28)
	back.custom_minimum_size = Vector2(560, 84)
	back.pressed.connect(_show.bind(""))
	return dim


func _show(n: String) -> void:
	Sfx.play(self, "tap", 0.0)
	play_panel.visible = n == "PlayPanel"
	shop_panel.visible = n == "ShopPanel"
	chapters_panel.visible = n == "ChaptersPanel"
	levels_panel.visible = n == "LevelsPanel"


func _go(where: String) -> void:
	if where == "CHAPTERS":
		_show("ChaptersPanel")
		return
	Sfx.play(self, "tap", 0.0)
	get_tree().change_scene_to_file(SCENES[where])


func _soon(_what: String) -> void:
	Sfx.play(self, "tap", 0.0)
	_toast("NOT YET")


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		_show("")
	if e is InputEventScreenTouch:
		if e.pressed:
			_swipe_x = e.position.x
		elif _swipe_x >= 0.0:
			var dx: float = e.position.x - _swipe_x
			_swipe_x = -1.0
			if absf(dx) > 60.0:
				_step(1 if dx < 0.0 else -1)


func _layout() -> void:
	var s := size
	var wide := s.x > s.y * 1.1
	var top := UIStyle.top_inset(s)
	var bot := UIStyle.bottom_left_inset(s).y + 40.0
	var m := 40.0
	var left_w := s.x * 0.56 if wide else s.x
	title.position = Vector2(0, top)
	title.size = Vector2(left_w, 80)
	run_lbl.position = Vector2(0, top + 80)
	run_lbl.size = Vector2(left_w, 36)
	scrap_lbl.size = scrap_lbl.get_minimum_size()
	scrap_lbl.position = Vector2(s.x - scrap_lbl.size.x - m, top + 8)
	var bh := bottom.get_combined_minimum_size().y
	if wide:
		bottom.position = Vector2(left_w + m, (s.y - bh) * 0.5)
		bottom.size = Vector2(s.x - left_w - m * 2, bh)
		view.position = Vector2(0, top + 120)
		view.size = Vector2(left_w, s.y - top - 120 - bot)
	else:
		bottom.position = Vector2(m, s.y - bot - bh)
		bottom.size = Vector2(s.x - m * 2, bh)
		view.position = Vector2(0, top + 120)
		view.size = Vector2(s.x, s.y - top - 120 - bot - bh - m)
	toast.position = Vector2(0, view.position.y + view.size.y - 70)
	toast.size = Vector2(left_w, 60)
	slot_lbl.size = Vector2(360, 64)
	slot_lbl.position = Vector2((left_w - 360) * 0.5, view.position.y + view.size.y - 150)
	prev_btn.size = Vector2(90, 90)
	prev_btn.position = slot_lbl.position + Vector2(-110, -13)
	next_btn.size = Vector2(90, 90)
	next_btn.position = slot_lbl.position + Vector2(380, -13)


func _chapters() -> Control:
	var dim := _panel("ChaptersPanel", "CHAPTERS", [], _go)
	var box := dim.get_node("Box") as VBoxContainer
	for ch in Levels.CHAPTERS.size():
		var open := Levels.chapter_open(ch)
		var b := _button(box, "Chapter%d" % ch, "", 34, 6.0 if open else 3.0, UIStyle.accent().darkened(0.3) if open else Color(0.3, 0.28, 0.27))
		b.text = "%s\nCHAPTER %d, %d LEVELS" % [Levels.CHAPTERS[ch][0], ch + 1, Levels.PER_CHAPTER] if open else "CHAPTER %d   LOCKED" % (ch + 1)
		b.custom_minimum_size = Vector2(560, 220 if open else 84)
		b.disabled = not open
		b.pressed.connect(_open_chapter.bind(ch))
		if open: _build_cover(b)
	box.move_child(box.get_node("Back"), box.get_child_count() - 1)
	levels_panel = _panel("LevelsPanel", Levels.CHAPTERS[0][0], [], _go)
	_level_rows(levels_panel.get_node("Box") as VBoxContainer, 0)
	return dim


func _level_rows(box: VBoxContainer, ch: int) -> void:
	for lv in range(1, Levels.PER_CHAPTER + 1):
		var open := Levels.level_open(ch, lv)
		var b := _button(box, "L%d" % lv, "LEVEL %d   %s" % [lv, "%d KILLS" % Levels.kills_needed(lv) if open else "SOON"], 30)
		b.custom_minimum_size = Vector2(560, 96)
		b.disabled = not open
		b.pressed.connect(_play_level.bind(ch, lv))
		box.move_child(b, box.get_child_count() - 2)


func _open_chapter(ch: int) -> void:
	Sfx.play(self, "tap", 0.0)
	Levels.chapter = ch
	_show("LevelsPanel")


func _play_level(ch: int, lv: int) -> void:
	Sfx.play(self, "tap", 0.0)
	Levels.chapter = ch
	Levels.pending = lv
	get_tree().change_scene_to_file(Levels.CHAPTERS[ch][1])


func _build_slot() -> void:
	_dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dark.albedo_color = Color(0.03, 0.03, 0.04)
	blade = hero.sword_node
	slot = 0 if Loadout.fists() else Loadout.picked
	slot_lbl = _label("Slot", "", 30, UIStyle.INK)
	ScrapLook.plate(slot_lbl, 6.0, 3.0)
	prev_btn = _button(self, "Prev", "<", 40)
	prev_btn.pressed.connect(_step.bind(-1))
	next_btn = _button(self, "Next", ">", 40)
	next_btn.pressed.connect(_step.bind(1))
	gun = load("res://props/big_gun.tscn").instantiate()
	blade.get_parent().add_child(gun)
	_show_slot()


func _step(d: int) -> void:
	Sfx.play(self, "tap", 0.0)
	slot = wrapi(slot + d, 0, Loadout.WEAPONS.size())
	_show_slot()


func _show_slot() -> void:
	var own := Loadout.owned(slot)
	blade.visible = slot == 1 or slot == 2
	blade.scale = Vector3.ONE * (1.6 if slot == 2 else 1.0)
	gun.visible = slot == 3
	_silhouette(blade, not own)
	_silhouette(gun, not own)
	var txt: String = Loadout.name_of(slot)
	if Loadout.soon(slot):
		txt += "   SOON"
	elif not own:
		txt += "   %d SCRAP" % Loadout.price(slot)
	slot_lbl.text = txt
	if own:
		Loadout.pick(slot)


func _silhouette(n: Node3D, on: bool) -> void:
	for c in n.find_children("*", "GeometryInstance3D", true, false):
		c.material_overlay = _dark if on else null


func _buy() -> void:
	Sfx.play(self, "tap", 0.0)
	var lv := Progress.peek_level()
	if Loadout.owned(1):
		return
	if lv < 2:
		_toast("LEVEL 2 FIRST")
		return
	if not Loadout.buy(1, lv):
		_toast("NEED %d SCRAP" % Loadout.price(1))
		return
	Loadout.pick(1)
	slot = 1
	_show_slot()
	_refresh_shop()


func _refresh_shop() -> void:
	if Loadout.owned(1):
		katana_btn.text = "KATANA   OWNED"
	elif Progress.peek_level() < 2:
		katana_btn.text = "KATANA   LEVEL 2"
	else:
		katana_btn.text = "KATANA   %d SCRAP" % Loadout.price(1)
	katana_btn.disabled = Loadout.owned(1)
	scrap_lbl.text = "%d SCRAP" % Wallet.balance()
	shop_panel.get_node("Box/Head").text = "SHOP   %d SCRAP" % Wallet.balance()


func _toast(msg: String) -> void:
	toast.text = msg
	toast.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(0.6)
	tw.tween_property(toast, "modulate:a", 0.0, 0.4)


func _build_cover(b: Button) -> void:
	var vc := SubViewportContainer.new()
	vc.name = "Cover"
	vc.stretch = true
	vc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vc.position = Vector2(14, 14)
	vc.size = Vector2(532, 118)
	b.add_child(vc)
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vc.add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.47, 0.5)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.3
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(30, 0.05, 16)
	ground.mesh = bm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.22, 0.17, 0.13)
	ground.material_override = gm
	world.add_child(ground)
	for row in COVER:
		var p := load("res://props/%s.tscn" % row[0]).instantiate() as Node3D
		p.position = row[1]
		p.rotation.y = row[2]
		world.add_child(p)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.7, 4.6)
	cam.fov = 32
	world.add_child(cam)
	cam.look_at(Vector3(0, 0.5, 0))
	var l := _label("Name", b.text, 26, UIStyle.INK)
	l.reparent(b, false)
	l.position = Vector2(0, 136)
	l.size = Vector2(560, 72)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.04))
	b.text = ""
