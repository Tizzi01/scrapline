@tool
class_name JunkyardChapter
extends Node3D

# chapter 1, the junkyard

signal built

@export var palette: JunkTheme   # empty = themes/junkyard.tres

@export var arena_size := Vector2(22, 26):   # x by z
	set(v):
		arena_size = v
		if is_inside_tree():
			_fit_walls()

@export var lighting_from_theme := true   # off = keep your own sun and sky

@export_group("Editor buttons")

@export var refresh_now := false:
	set(v):
		if v and Engine.is_editor_hint() and is_inside_tree():
			refresh()

@export var regenerate_layout := false:   # fences, ground, spawns stay
	set(v):
		if v and Engine.is_editor_hint() and is_inside_tree():
			JunkLayoutGen.regenerate(self, layout_seed)

@export var layout_seed := 0   # 0 = random each time

var sun: DirectionalLight3D
var world_env: WorldEnvironment
var layout_root: Node3D  # the Props node
var ground: JunkGround
var is_built := false
var build_ms := {}

var spawn: Vector3:
	get:
		return marker_pos("PlayerSpawn", Vector3(0, 0, 4.5))


func _ready() -> void:
	_grab_nodes()

	# else the ground shader sits on blank defaults and the yard is blown out
	if Engine.is_editor_hint():
		Looks.reset_from_theme()
		if lighting_from_theme:
			_lighting(theme_res())
		return

	# f6 on this scene
	if get_parent() == get_tree().root:
		_solo_camera()
		build()


func _grab_nodes() -> void:
	sun = get_node_or_null("Lighting/Sun") as DirectionalLight3D
	world_env = get_node_or_null("Lighting/Sky") as WorldEnvironment
	layout_root = get_node_or_null("Props") as Node3D
	ground = get_node_or_null("Ground") as JunkGround


func theme_res() -> JunkTheme:
	return palette if palette != null else JunkTheme.get_default()


func marker_pos(marker: String, fallback: Vector3) -> Vector3:
	var m := get_node_or_null("Spawns/" + marker) as Node3D
	if m == null:
		return fallback
	return m.global_position if m.is_inside_tree() else m.position


func junk_props() -> Array[JunkProp]:
	var out: Array[JunkProp] = []
	for n in find_children("*", "Node3D", true, false):
		if n is JunkProp:
			out.append(n as JunkProp)
	return out


func prop(prop_name: String) -> Node3D:
	return find_child(prop_name, true, false) as Node3D


# progress(0..1), step(name)
func build(progress: Callable = Callable(), step: Callable = Callable()) -> void:
	_grab_nodes()
	var th := theme_res()

	_say(step, "LIGHTING THE YARD")
	Looks.reset_from_theme()
	if lighting_from_theme:
		_lighting(th)
	_fit_walls()
	_report(progress, 0.08)
	await get_tree().process_frame

	_say(step, "LAYING THE GROUND")
	var t0 := Time.get_ticks_msec()
	if ground != null:
		ground.build(junk_props())
	build_ms["ground"] = Time.get_ticks_msec() - t0
	_report(progress, 0.25)
	await get_tree().process_frame

	# ~40 ms a frame, keeps the bar moving
	_say(step, "PILING THE JUNK")
	t0 = Time.get_ticks_msec()
	var props := junk_props()
	var slice := Time.get_ticks_msec()
	for i in props.size():
		props[i].rebuild()
		var slow := Time.get_ticks_msec() - slice > 40
		if slow and i < props.size() - 1:
			_report(progress, 0.25 + 0.7 * float(i + 1) / props.size())
			await get_tree().process_frame
			slice = Time.get_ticks_msec()
	build_ms["props"] = Time.get_ticks_msec() - t0

	_report(progress, 0.96)
	print("JUNKYARD build ms: ", build_ms)
	is_built = true
	built.emit()


func _report(progress: Callable, v: float) -> void:
	if progress.is_valid():
		progress.call(v)


func _say(step: Callable, what: String) -> void:
	if step.is_valid():
		step.call(what)


func refresh() -> void:
	_grab_nodes()
	Looks.reset_from_theme()
	if lighting_from_theme:
		_lighting(theme_res())
	_fit_walls()
	if ground != null:
		ground.build(junk_props())
	for p in junk_props():
		p.rebuild()


# debug panel calls this
func apply_theme() -> void:
	_lighting(theme_res())


func _lighting(th: JunkTheme) -> void:
	if sun == null or world_env == null:
		return

	var env := world_env.environment
	if env == null:
		env = Environment.new()
		world_env.environment = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = th.background
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = th.ambient_color
	env.ambient_light_energy = th.ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 5.0
	env.fog_enabled = th.fog_enabled
	env.fog_light_color = th.fog_color
	env.fog_density = th.fog_density

	var el := deg_to_rad(th.sun_elevation)
	var az := deg_to_rad(th.sun_azimuth)
	var to_sun := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
	sun.transform = Transform3D(Basis.looking_at(-to_sun, Vector3.UP), Vector3(0, 20, 0))

	sun.light_color = th.sun_color
	sun.light_energy = th.sun_energy_toon if Looks.outline_on else th.sun_energy
	sun.shadow_enabled = true
	sun.shadow_blur = th.shadow_blur
	sun.shadow_opacity = th.shadow_opacity
	sun.shadow_bias = 0.1
	sun.shadow_normal_bias = 2.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL

	# no fade, shadows look the same wherever you walk
	sun.directional_shadow_max_distance = th.shadow_distance
	sun.directional_shadow_fade_start = 1.0
	sun.light_angular_distance = 1.0


func _fit_walls() -> void:
	var walls := get_node_or_null("Walls") as StaticBody3D
	if walls == null:
		return
	walls.add_to_group("solid")

	var hx := arena_size.x * 0.5
	var hz := arena_size.y * 0.5
	var t := 3.0  # wall thickness
	var h := 6.0  # wall height

	var long_x := Vector3(hx * 2.0 + t * 2.0, h, t)
	var long_z := Vector3(t, h, hz * 2.0 + t * 2.0)
	_fit_box(walls, "North", long_x, Vector3(0, h * 0.5, -hz - t * 0.5))
	_fit_box(walls, "South", long_x, Vector3(0, h * 0.5, hz + t * 0.5))
	_fit_box(walls, "West", long_z, Vector3(-hx - t * 0.5, h * 0.5, 0))
	_fit_box(walls, "East", long_z, Vector3(hx + t * 0.5, h * 0.5, 0))


func _fit_box(walls: Node, wall_name: String, size: Vector3, at: Vector3) -> void:
	var cs := walls.get_node_or_null(wall_name) as CollisionShape3D
	if cs == null:
		return
	var box := cs.shape as BoxShape3D
	if box == null:
		box = BoxShape3D.new()
		cs.shape = box
	box.size = size
	cs.position = at


# f6 camera
func _solo_camera() -> void:
	var cam := Camera3D.new()
	cam.name = "SoloCamera"
	cam.fov = 42.0
	cam.far = 220.0
	add_child(cam)
	cam.look_at_from_position(spawn + Vector3(0, 16, 11), spawn)
	cam.current = true
