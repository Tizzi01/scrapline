class_name LevelRun
extends Node
# one level: 3 stars in the yard, kill enough robots to clear it

const STAR_COL := Color(1.0, 0.85, 0.3)

var level := -1
var needed := 0
var kills := 0
var picked := 0
var done := false
var stars: Array[Node3D] = []
var boss: JunkBoss

var _player: Node3D
var _spawner: DummySpawner
var _label: Label
var _hp: Label
var _pause_lbl: Label
var _t := 0.0
var _spawn_t := 0.0
var _seen := {}
var _scrap0 := 0


func _ready() -> void:
	_player = get_node_or_null("../Player")
	_spawner = get_node_or_null("../Dummies")
	if Levels.pending > 0:
		begin(Levels.pending)
		_corner_buttons()


func begin(lv: int) -> void:
	level = lv
	needed = Levels.kills_needed(lv)
	kills = 0
	_scrap0 = Wallet.balance()
	picked = 0
	done = false
	_seen.clear()
	for s in stars:
		s.queue_free()
	stars.clear()
	for i in Levels.STARS:
		stars.append(_make_star(_open_spot()))
	if _spawner != null and not _spawner.spawned.is_connected(_watch):
		_spawner.spawned.connect(_watch)
	if _spawner != null:
		for d in _spawner.all(): _watch(d)
	if lv == Levels.PER_CHAPTER: _spawn_boss()
	_build_hud()
	_refresh()
	if boss != null:
		_banner("JUNK BOSS\nbreak every limb", Color(1.0, 0.35, 0.3))
	else:
		_banner("LEVEL %d" % lv, STAR_COL)


func _watch(r: Node) -> void:
	if r is CyborgDummy and not r.has_meta("level_run"):
		r.set_meta("level_run", true)
		r.destroyed.connect(_on_kill)


func _on_kill() -> void:
	if done or level < 0:
		return
	kills += 1
	_refresh()
	if _label != null:
		_label.modulate = Color(1.0, 0.85, 0.2)
		var tw := create_tween()
		tw.tween_property(_label, "modulate", Color(1, 1, 1), 0.3)
	if kills >= needed and boss == null:
		_finish()


func _process(dt: float) -> void:
	if level < 0 or done or _player == null:
		return
	_t += dt
	for s in stars:
		if not s.visible: continue
		s.rotation.y += dt * 2.0
		s.position.y = 0.9 + sin(_t * 3.0 + s.position.x) * 0.15
		if s.global_position.distance_to(_player.global_position + Vector3.UP * 0.9) < 1.1: _pick(s)
	_spawn_t += dt
	if _spawn_t > 4.0 and _spawner != null and _spawner.all().size() < 2 + level:
		_spawn_t = 0.0
		var at := _player.global_position + Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-2.0, 4.0))
		var pool := [0]
		if level >= 2: pool.append(2)
		if level >= 3: pool.append(1)
		if level >= 4: pool.append(3)
		if level >= 4: pool.append(4)
		var kind: int = pool[randi() % pool.size()]
		_warn(at, kind)


func _pick(s: Node3D) -> void:
	s.visible = false
	picked += 1
	Sfx.play(self, "orb", 0.0)
	_refresh()


func _make_star(at: Vector3) -> Node3D:
	var v := PackedVector3Array()
	for i in 10:
		var a := TAU * i / 10.0
		var b := TAU * (i + 1) / 10.0
		var ra := 0.42 if i % 2 == 0 else 0.18
		var rb := 0.18 if i % 2 == 0 else 0.42
		v.append(Vector3.ZERO)
		v.append(Vector3(cos(a) * ra, sin(a) * ra, 0.0))
		v.append(Vector3(cos(b) * rb, sin(b) * rb, 0.0))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = STAR_COL
	var mi := MeshInstance3D.new()
	mi.name = "Star"
	mi.mesh = am
	mi.material_override = m
	add_child(mi)
	mi.global_position = Vector3(at.x, 0.9, at.z)
	return mi


func _open_spot() -> Vector3:
	var space := get_viewport().get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.6
	q.shape = ball
	for i in 40:
		var p := Vector3(randf_range(-8.0, 8.0), 1.2, randf_range(-9.0, 9.0))
		if _player != null and p.distance_to(_player.global_position) < 3.0: continue
		q.transform = Transform3D(Basis(), p)
		if space.intersect_shape(q, 1).is_empty(): return p
	return Vector3(2.0, 0.0, 2.0)


func _build_hud() -> void:
	var layer := get_node_or_null("../HUD/Combat")
	if layer == null or _label != null: return
	_label = Label.new()
	_label.name = "LevelLine"
	_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_label.position = Vector2(-320, 60)
	_label.size = Vector2(640, 40)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 26)
	_label.add_theme_color_override("font_color", STAR_COL)
	_label.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	_label.add_theme_constant_override("outline_size", 8)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_label)
	_hp = Label.new()
	_hp.name = "HpLine"
	_hp.position = Vector2(24, 24)
	_hp.add_theme_font_size_override("font_size", 30)
	_hp.add_theme_color_override("font_color", Color(1.0, 0.4, 0.35))
	_hp.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	_hp.add_theme_constant_override("outline_size", 8)
	_hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_hp)
	var hh := _player.get_node_or_null("HingeHealth") as HingeHealth
	if hh != null:
		hh.changed.connect(_on_hp)
		_on_hp(hh.hp, hh.max_hp())


func _refresh() -> void:
	if _label != null: _label.text = "LEVEL %d   %d / %d ROBOTS" % [level, kills, needed] + ("   BOSS" if boss != null else "")


func _intro(kind: int) -> void:
	if kind == 0 or _seen.has(kind):
		return
	_seen[kind] = true
	var names := {1: "CHARGER\nit rushes, step aside", 2: "GUNNER\nclose the distance", 3: "SHIELD BOT\nhit it from behind", 4: "BOMBER\ncut it before it blows"}
	_banner(names.get(kind, ""), Color(1.0, 0.5, 0.35))


func _banner(text: String, col: Color) -> void:
	var layer := get_node_or_null("../HUD/Combat")
	if layer == null:
		return
	var lb := Label.new()
	lb.text = text
	lb.set_anchors_preset(Control.PRESET_CENTER)
	lb.position = Vector2(-320, -30)
	lb.size = Vector2(640, 120)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.add_theme_font_size_override("font_size", 38)
	lb.add_theme_color_override("font_color", col)
	lb.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	lb.add_theme_constant_override("outline_size", 10)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(lb)
	var tw := create_tween()
	tw.tween_interval(1.7)
	tw.tween_property(lb, "modulate:a", 0.0, 0.6)
	tw.tween_callback(lb.queue_free)


func _finish() -> void:
	done = true
	Levels.set_stars(Levels.chapter, level, maxi(1, picked))
	var dim := ColorRect.new()
	dim.name = "LevelDone"
	dim.color = Color(0, 0, 0, 0.7)
	dim.theme = UIStyle.gui_theme()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 24)
	dim.add_child(box)
	var head := Label.new()
	head.text = "CHAPTER CLEAR\nthe junkyard is yours" if level >= Levels.PER_CHAPTER else "LEVEL %d CLEAR\n%d ROBOTS SCRAPPED" % [level, kills]
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 56)
	head.add_theme_color_override("font_color", STAR_COL)
	box.add_child(head)
	var earned := Wallet.balance() - _scrap0
	var scrap := Label.new()
	scrap.text = "+%d SCRAP  (TOTAL %d)" % [earned, Wallet.balance()]
	scrap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scrap.add_theme_font_size_override("font_size", 34)
	scrap.add_theme_color_override("font_color", STAR_COL)
	box.add_child(scrap)
	var stars_lb := Label.new()
	stars_lb.text = "STARS %d / %d" % [picked, Levels.STARS]
	stars_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stars_lb.add_theme_font_size_override("font_size", 30)
	stars_lb.add_theme_color_override("font_color", STAR_COL)
	box.add_child(stars_lb)
	if level < Levels.PER_CHAPTER:
		var nx := Button.new()
		nx.name = "NextLevel"
		nx.text = "NEXT LEVEL"
		nx.custom_minimum_size = Vector2(500, 110)
		nx.pressed.connect(_next)
		box.add_child(nx)
	var next := Button.new()
	next.name = "Next"
	next.text = "BACK TO LOBBY"
	next.custom_minimum_size = Vector2(500, 110)
	next.pressed.connect(_lobby)
	box.add_child(next)
	var layer := get_node_or_null("../HUD/Combat")
	if layer != null: layer.add_child(dim)
	else: add_child(dim)


func _next() -> void:
	Levels.pending = level + 1
	get_tree().reload_current_scene()


func _lobby() -> void:
	Levels.pending = -1
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _corner_buttons() -> void:
	var layer := get_node_or_null("../HUD/Combat")
	if layer == null:
		return
	var row := HBoxContainer.new()
	row.theme = UIStyle.gui_theme()
	row.offset_left = 16
	row.offset_top = 200
	row.process_mode = Node.PROCESS_MODE_ALWAYS
	for t in ["PAUSE", "RESTART", "LOBBY"]:
		var b := Button.new()
		b.text = t
		b.name = t.capitalize()
		b.custom_minimum_size = Vector2(200, 90)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_corner.bind(b))
		row.add_child(b)
	layer.add_child(row)
	_pause_lbl = Label.new()
	_pause_lbl.text = "PAUSED"
	_pause_lbl.set_anchors_preset(Control.PRESET_CENTER)
	_pause_lbl.position = Vector2(-120, -40)
	_pause_lbl.add_theme_font_size_override("font_size", 64)
	_pause_lbl.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_lbl.visible = false
	layer.add_child(_pause_lbl)


func _corner(b: Button) -> void:
	if b.text == "LOBBY":
		get_tree().paused = false
		_lobby()
		return
	if b.text == "RESTART":
		get_tree().paused = false
		Levels.pending = level
		get_tree().reload_current_scene()
		return
	get_tree().paused = not get_tree().paused
	b.text = "GO" if get_tree().paused else "PAUSE"
	if _pause_lbl != null:
		_pause_lbl.visible = get_tree().paused


func _spawn_boss() -> void:
	boss = (load("res://props/junk_boss.tscn") as PackedScene).instantiate() as JunkBoss
	boss.name = "JunkBoss"
	get_parent().add_child(boss)
	var p := _open_spot()
	boss.global_position = Vector3(p.x, 0.0, p.z)
	boss.destroyed.connect(_on_boss)
	boss.enraged.connect(_on_enrage)


func _on_boss() -> void:
	boss = null
	if kills >= needed: _finish()


func _on_hp(hp: int, mx: int) -> void:
	if _hp != null:
		_hp.text = "HP %d / %d" % [hp, mx]
		var frac := clampf(float(hp) / float(maxi(1, mx)), 0.0, 1.0)
		_hp.add_theme_color_override("font_color", Color(0.3, 0.9, 0.4).lerp(Color(1.0, 0.25, 0.2), 1.0 - frac))


func _warn(at: Vector3, kind: int) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.5
	ring.outer_radius = 0.75
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.15, 0.12, 0.95)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mi := MeshInstance3D.new()
	mi.mesh = ring
	mi.material_override = m
	add_child(mi)
	mi.global_position = Vector3(at.x, 0.1, at.z)
	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3(1.6, 1.0, 1.6), 0.6).from(Vector3(0.5, 1.0, 0.5))
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.6)
	tw.tween_callback(_spawn_done.bind(at, kind, mi))

func _spawn_done(at: Vector3, kind: int, ring: Node3D) -> void:
	ring.queue_free()
	if _spawner == null or done:
		return
	_intro(kind)
	_spawner.spawn_walker(at, kind)


func _on_enrage() -> void:
	_banner("JUNK BOSS\nENRAGED", Color(1.0, 0.2, 0.15))
