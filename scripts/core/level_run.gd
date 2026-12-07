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
var _t := 0.0
var _spawn_t := 0.0


func _ready() -> void:
	_player = get_node_or_null("../Player")
	_spawner = get_node_or_null("../Dummies")
	if Levels.pending > 0:
		begin(Levels.pending)


func begin(lv: int) -> void:
	level = lv
	needed = Levels.kills_needed(lv)
	kills = 0
	picked = 0
	done = false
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


func _watch(r: Node) -> void:
	if r is CyborgDummy and not r.has_meta("level_run"):
		r.set_meta("level_run", true)
		r.destroyed.connect(_on_kill)


func _on_kill() -> void:
	if done or level < 0:
		return
	kills += 1
	_refresh()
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
	if _spawn_t > 4.0 and _spawner != null and _spawner.all().size() < 3:
		_spawn_t = 0.0
		_spawner.spawn_walker(_player.global_position + Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-2.0, 4.0)))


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


func _refresh() -> void:
	if _label != null: _label.text = "LEVEL %d   %d / %d SCRAPPED   %d / %d STARS" % [level, kills, needed, picked, Levels.STARS] + ("   BOSS" if boss != null else "")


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
	head.text = "LEVEL %d CLEAR\n%d / %d STARS" % [level, maxi(1, picked), Levels.STARS]
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 56)
	head.add_theme_color_override("font_color", STAR_COL)
	box.add_child(head)
	var next := Button.new()
	next.name = "Next"
	next.text = "NEXT LEVEL" if level < Levels.PER_CHAPTER else "BACK TO LOBBY"
	next.custom_minimum_size = Vector2(500, 110)
	next.pressed.connect(_next)
	box.add_child(next)
	var back := Button.new()
	back.name = "Lobby"
	back.text = "LOBBY"
	back.custom_minimum_size = Vector2(500, 90)
	back.pressed.connect(_lobby)
	box.add_child(back)
	var layer := get_node_or_null("../HUD/Combat")
	if layer != null: layer.add_child(dim)
	else: add_child(dim)


func _next() -> void:
	if level >= Levels.PER_CHAPTER: _lobby()
	else:
		Levels.pending = level + 1
		get_tree().reload_current_scene()


func _lobby() -> void:
	Levels.pending = -1
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _spawn_boss() -> void:
	boss = (load("res://props/junk_boss.tscn") as PackedScene).instantiate() as JunkBoss
	boss.name = "JunkBoss"
	get_parent().add_child(boss)
	var p := _open_spot()
	boss.global_position = Vector3(p.x, 0.0, p.z)
	boss.destroyed.connect(_on_boss)


func _on_boss() -> void:
	boss = null
	if kills >= needed: _finish()
