@tool
class_name JunkyardChapter
extends Node3D

# Chapter 1, the junkyard. every part is a real node in junkyard.tscn,.
# This script only wires it up at load (ARCHITECTURE.txt, "How to tinker in Godot").

signal built

@export var palette: JunkTheme  ## Colours, sun, fog. empty = themes/junkyard.tres.

@export var arena_size := Vector2(22, 26):  ## Walkable floor (m, x by z), safety walls on its edge.
	set(v):
		arena_size = v
		if is_inside_tree():
			_fit_walls()

@export var lighting_from_theme := true  ## On = Sun / Sky copy the theme at load, off = keep yours.

@export_group("Editor buttons")

@export var refresh_now := false:  ## Tick: re-apply theme, refit walls, rebuild ground and props.
	set(v):
		if v and Engine.is_editor_hint() and is_inside_tree():
			refresh()

@export var regenerate_layout := false:  ## Tick: re-roll Props (fences, ground, spawns stay).
	set(v):
		if v and Engine.is_editor_hint() and is_inside_tree():
			JunkLayoutGen.regenerate(self, layout_seed)

@export var layout_seed := 0  ## 0 = new random layout each time, else always the same one.

var sun: DirectionalLight3D
var world_env: WorldEnvironment
var layout_root: Node3D  # The Props node (tests drop extra props in here).
var ground: JunkGround
var is_built := false
var build_ms := {}

# Where Hinge starts (Spawns/PlayerSpawn).
var spawn: Vector3:
	get:
		return marker_pos("PlayerSpawn", Vector3(0, 0, 4.5))


func _ready() -> void:
	_grab_nodes()

	# Editor: show the theme's sun right away.
	if Engine.is_editor_hint():
		if lighting_from_theme:
			_lighting(theme_res())
		return

	# Ran on its own (F6 on this scene): build it and look at it from above.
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


# A spawn marker's spot (Spawns/<name>), or the fallback.
func marker_pos(marker: String, fallback: Vector3) -> Vector3:
	var m := get_node_or_null("Spawns/" + marker) as Node3D
	if m == null:
		return fallback
	return m.global_position if m.is_inside_tree() else m.position


# Every JunkProp in the chapter (fences, props), in tree order.
func junk_props() -> Array[JunkProp]:
	var out: Array[JunkProp] = []
	for n in find_children("*", "Node3D", true, false):
		if n is JunkProp:
			out.append(n as JunkProp)
	return out


# A prop by name anywhere in the chapter (Crate_A, FenceNorth ...).
func prop(prop_name: String) -> Node3D:
	return find_child(prop_name, true, false) as Node3D


# ---- build at load

# Builds over a few frames. progress(0..1) after each real step, step(name) when new work starts.
func build(progress: Callable = Callable(), step: Callable = Callable()) -> void:
	_grab_nodes()
	var th := theme_res()

	# Lighting and walls.
	_say(step, "LIGHTING THE YARD")
	Looks.reset_from_theme()
	if lighting_from_theme:
		_lighting(th)
	_fit_walls()
	_report(progress, 0.08)
	await get_tree().process_frame

	# Ground (dirt, stains under props, tyre tracks, concrete pad).
	_say(step, "LAYING THE GROUND")
	var t0 := Time.get_ticks_msec()
	if ground != null:
		ground.build(junk_props())
	build_ms["ground"] = Time.get_ticks_msec() - t0
	_report(progress, 0.25)
	await get_tree().process_frame

	# Props, in time slices (~40 ms of work per frame) so the bar moves.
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


# Editor button: everything back in sync with the theme and the node positions.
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


# The debug panel calls this when the look changes (outline on / off, sliders).
func apply_theme() -> void:
	_lighting(theme_res())


# ---- sun + sky

func _lighting(th: JunkTheme) -> void:
	if sun == null or world_env == null:
		return

	# Sky / ambient.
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

	# Sun direction from elevation and azimuth.
	var el := deg_to_rad(th.sun_elevation)
	var az := deg_to_rad(th.sun_azimuth)
	var to_sun := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
	sun.transform = Transform3D(Basis.looking_at(-to_sun, Vector3.UP), Vector3(0, 20, 0))

	# Sun light and shadows.
	sun.light_color = th.sun_color
	sun.light_energy = th.sun_energy_toon if Looks.outline_on else th.sun_energy
	sun.shadow_enabled = true
	sun.shadow_blur = th.shadow_blur
	sun.shadow_opacity = th.shadow_opacity
	sun.shadow_bias = 0.1
	sun.shadow_normal_bias = 2.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL

	# Fixed shadow range, no fade, so shadows look the same wherever you walk.
	sun.directional_shadow_max_distance = th.shadow_distance
	sun.directional_shadow_fade_start = 1.0
	sun.light_angular_distance = 1.0


# ---- safety walls

# The 4 invisible boxes on the arena edge and the floor for rolling props.
func _fit_walls() -> void:
	var walls := get_node_or_null("Walls") as StaticBody3D
	if walls == null:
		return
	walls.add_to_group("solid")

	var hx := arena_size.x * 0.5
	var hz := arena_size.y * 0.5
	var t := 3.0  # Wall thickness.
	var h := 6.0  # Wall height.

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


# F6 on the chapter alone: a plain camera looking down at the spawn.
func _solo_camera() -> void:
	var cam := Camera3D.new()
	cam.name = "SoloCamera"
	cam.fov = 42.0
	cam.far = 220.0
	add_child(cam)
	cam.look_at_from_position(spawn + Vector3(0, 16, 11), spawn)
	cam.current = true
