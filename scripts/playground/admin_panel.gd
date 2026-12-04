class_name AdminPanel
extends Node
# the playground's admin bar: a strip of buttons along the top of the screen
# spawn robots, clear them, pause the waves, god mode, free cooldowns, hold, slow motion
# it sits under Powers next to SandboxTools and flips the same switches the keys do

@export var spawn_distance := 4.0   # how far from hinge a single robot pops in

# [id, label, is a switch]
const BUTTONS := [
	["spawn", "SPAWN 1", false],
	["spawn4", "SPAWN 4", false],
	["clear", "CLEAR", false],
	["reset", "RESET CD", false],
	["od", "OVERDRIVE", false],
	["heal", "HEAL", false],
	["waves", "WAVES", true],
	["god", "GOD", true],
	["free", "FREE CD", true],
	["hold", "HOLD", true],
	["slow", "SLOW", true],
	["home", "RESPAWN", false],
	["hook", "HOOK", true],
	["hurt", "HURT", false],
	["light", "LIGHT", true],
	["die", "DIE", false],
	["grid", "GRID", true],
	["floor", "FLOOR", false],
	["cam", "CAM", true],
]

const HOOK_SCENE := "res://props/crane_hook.tscn"
const GRID_SHADER := "res://art/shaders/playground_grid.gdshader"
const FREE_CAM := preload("res://scripts/playground/free_cam.gd")

# FLOOR cycles through these: floor colour, sky colour
const FLOORS := [
	[Color(0.93, 0.93, 0.92), Color(0.94, 0.94, 0.93)],   # white, the default
	[Color(0.55, 0.56, 0.58), Color(0.62, 0.63, 0.66)],   # grey
	[Color(0.16, 0.16, 0.18), Color(0.10, 0.10, 0.12)],   # dark
]

var waves_on := false   # the playground starts quiet, the bar turns the waves on
var bar: PanelContainer
var buttons := {}       # id -> Button
var hook: CraneHook     # the swinging crane hook while the HOOK switch is on
var light: SpotLight3D  # the hard shadow lamp while the LIGHT switch is on
var grid_on := false
var floor_step := 0
var free_cam: Node      # the FreeCam while the CAM switch is on
var _ambient_before := 1.0
var _grid_mat: ShaderMaterial

var _built := false
var _tools: SandboxTools
var _waves: WaveDirector


func _process(_d: float) -> void:
	if _built:
		_refresh()
		return
	var scene := Power.scene_of(self)
	if scene == null or scene.get("boot_done") != true:
		return
	var layer := scene.get_node_or_null("HUD/Controls") as CanvasLayer
	if layer == null:
		return

	_tools = get_parent().get_node_or_null("SandboxTools") as SandboxTools
	_waves = scene.get_node_or_null("WaveDirector") as WaveDirector
	_built = true
	_build(layer)
	_set_waves(false)


# ---- the buttons

func press(id: String) -> void:
	Sfx.play(self, "tap")
	match id:
		"spawn":
			spawn_one()
		"spawn4":
			if _tools != null:
				_tools.spawn_ring()
		"clear":
			if _tools != null:
				_tools.clear_yard()
		"reset":
			if _tools != null:
				_tools.reset_cooldowns()
		"od":
			if _tools != null:
				_tools.fill_overdrive()
		"heal":
			heal()
		"home":
			respawn()
		"waves":
			_set_waves(not waves_on)
		"god":
			if _tools != null:
				_tools.toggle_god()
		"free":
			if _tools != null:
				_tools.toggle_free_cooldowns()
		"hold":
			if _tools != null:
				_tools.toggle_hold()
		"slow":
			if _tools != null:
				_tools.toggle_slow()
		"hook":
			toggle_hook()
		"hurt":
			hurt()
		"light":
			toggle_light()
		"die":
			die()
		"grid":
			toggle_grid()
		"floor":
			cycle_floor()
		"cam":
			toggle_cam()
	_refresh()


# one robot a few steps from hinge, in a random direction
func spawn_one() -> void:
	var scene := Power.scene_of(self)
	var spawner := scene.get_node_or_null("Dummies") as DummySpawner
	var player := scene.get_node_or_null("Player") as Node3D
	if spawner == null or player == null:
		return
	var a := randf() * TAU
	var at := player.global_position + Vector3(sin(a), 0.0, cos(a)) * spawn_distance
	# spawn_walker shifts 4 m toward -z on its own, so undo that first
	spawner.spawn_walker(at + Vector3(0, 0, 4.0))


# hearts back to full
func heal() -> void:
	var scene := Power.scene_of(self)
	var health := scene.get_node_or_null("Player/HingeHealth") as HingeHealth
	if health == null or not health.alive:
		return
	health.hp = health.settings.max_hp
	health.changed.emit(health.hp, health.settings.max_hp)


# one heart off, so the hurt flash, the hearts and the death flow can be tried without a robot
func hurt() -> void:
	var scene := Power.scene_of(self)
	var health := scene.get_node_or_null("Player/HingeHealth") as HingeHealth
	if health == null or not health.alive:
		return
	health.invuln = 0.0
	health.take_hit(1, Vector3(0, 0, 1))


# every heart gone at once, to watch the death and the respawn
func die() -> void:
	var scene := Power.scene_of(self)
	var health := scene.get_node_or_null("Player/HingeHealth") as HingeHealth
	if health == null or not health.alive:
		return
	health.invuln = 0.0
	health.take_hit(health.hp, Vector3(0, 0, 1))


# a hard lamp high over the arena that throws real shadows, on or off
# the white world's ambient light is turned down while it is on so the shadows read
func toggle_light() -> void:
	var scene := Power.scene_of(self)
	var chapter := scene.get_node_or_null("Junkyard") as JunkyardChapter
	if chapter == null:
		return
	var env: Environment = chapter.world_env.environment if chapter.world_env != null else null

	if light != null:
		light.get_parent().remove_child(light)
		light.queue_free()
		light = null
		if env != null:
			env.ambient_light_energy = _ambient_before
		return

	light = SpotLight3D.new()
	light.name = "AdminLight"
	light.light_energy = 6.0
	light.light_color = Color(1.0, 0.96, 0.9)
	light.spot_range = 30.0
	light.spot_angle = 60.0
	light.spot_attenuation = 0.6
	light.shadow_enabled = true
	light.shadow_bias = 0.05
	chapter.add_child(light)
	light.look_at_from_position(Vector3(3.0, 11.0, 4.0), Vector3(0.0, 0.0, 1.0), Vector3.FORWARD)
	if env != null:
		_ambient_before = env.ambient_light_energy
		env.ambient_light_energy = minf(_ambient_before, 0.35)


# a tiled grid on the floor, a line every metre, a heavy one every five
func toggle_grid() -> void:
	var floor_mesh := _floor_mesh()
	if floor_mesh == null:
		return
	grid_on = not grid_on
	if grid_on:
		if _grid_mat == null:
			_grid_mat = ShaderMaterial.new()
			_grid_mat.shader = load(GRID_SHADER) as Shader
			_grid_mat.set_shader_parameter("cell", 1.0)
			_grid_mat.set_shader_parameter("big_every", 5.0)
		_grid_mat.set_shader_parameter("base", FLOORS[floor_step][0])
		floor_mesh.material_override = _grid_mat
	else:
		floor_mesh.material_override = null


# white, grey, dark: the floor and the sky together
func cycle_floor() -> void:
	floor_step = (floor_step + 1) % FLOORS.size()
	_apply_floor()


func _apply_floor() -> void:
	var floor_mesh := _floor_mesh()
	var scene := Power.scene_of(self)
	var chapter := scene.get_node_or_null("Junkyard") as JunkyardChapter
	var col: Color = FLOORS[floor_step][0]
	if floor_mesh != null and floor_mesh.mesh != null:
		var m := floor_mesh.mesh.surface_get_material(0) as StandardMaterial3D
		if m != null:
			m.albedo_color = col
	if _grid_mat != null:
		_grid_mat.set_shader_parameter("base", col)
	if chapter != null and chapter.world_env != null and chapter.world_env.environment != null:
		chapter.world_env.environment.background_color = FLOORS[floor_step][1]


func _floor_mesh() -> MeshInstance3D:
	var scene := Power.scene_of(self)
	return scene.get_node_or_null("Junkyard/FloorMesh") as MeshInstance3D


# the camera unlocked: drag to orbit, wheel or pinch to zoom. off snaps it back where it was
func toggle_cam() -> void:
	if free_cam != null:
		free_cam.stop()
		free_cam.queue_free()
		free_cam = null
		return
	var scene := Power.scene_of(self)
	var rig := scene.get_node_or_null("CamRig") as CamRig
	if rig == null:
		return
	free_cam = FREE_CAM.new()
	free_cam.name = "FreeCam"
	add_child(free_cam)
	free_cam.start(rig, scene.get_node_or_null("HUD/Controls/Stick") as FloatStick,
		scene.get_node_or_null("HUD/Controls/SlashInput") as SlashInput)


# a crane hook swinging over the middle of the arena, on or off
func toggle_hook() -> void:
	if hook != null:
		hook.get_parent().remove_child(hook)
		hook.queue_free()
		hook = null
		return
	var scene := Power.scene_of(self)
	var chapter := scene.get_node_or_null("Junkyard") as JunkyardChapter
	if chapter == null or chapter.layout_root == null:
		return
	hook = (load(HOOK_SCENE) as PackedScene).instantiate() as CraneHook
	hook.name = "CraneHook"
	hook.position = Vector3(0, 0, 1.5)
	chapter.layout_root.add_child(hook)


# hinge back on the spawn spot with full hearts, for a clean retry
func respawn() -> void:
	var scene := Power.scene_of(self)
	var player := scene.get_node_or_null("Player") as Player
	var chapter := scene.get_node_or_null("Junkyard") as JunkyardChapter
	if player == null or chapter == null:
		return
	player.teleport(chapter.spawn)
	heal()


# the wave director keeps its timer, it just stops ticking while the waves are off
func _set_waves(on: bool) -> void:
	waves_on = on
	if _waves == null or _waves.player == null:
		return
	_waves.set_process(on)


func is_on(id: String) -> bool:
	match id:
		"waves":
			return waves_on
		"god":
			return _tools != null and _tools.god
		"free":
			return Power.free_cooldowns
		"hold":
			return _tools != null and _tools.hold
		"slow":
			return _tools != null and _tools.slow
		"hook":
			return hook != null
		"light":
			return light != null
		"grid":
			return grid_on
		"cam":
			return free_cam != null
	return false


# ---- the bar

func _build(layer: CanvasLayer) -> void:
	bar = PanelContainer.new()
	bar.name = "AdminBar"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.08, 0.82)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	bar.add_theme_stylebox_override("panel", sb)

	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	bar.add_child(grid)

	for row in BUTTONS:
		var b := Button.new()
		b.name = String(row[0]).capitalize()
		b.text = row[1]
		b.custom_minimum_size = Vector2(79, 44)
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", UIStyle.bold())
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(press.bind(row[0]))
		grid.add_child(b)
		buttons[row[0]] = b

	layer.add_child(bar)

	# top middle of the screen, anchored so it stays put whatever the window does
	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.anchor_top = 0.0
	bar.anchor_bottom = 0.0
	bar.offset_left = -350.0
	bar.offset_right = 350.0
	bar.offset_top = 30.0
	bar.offset_bottom = 30.0
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_END

	# a tap on the bar must never swing the blade or grab the stick
	var scene := Power.scene_of(self)
	for path in ["HUD/Controls/Stick", "HUD/Controls/SlashInput"]:
		var n := scene.get_node_or_null(path)
		if n != null and n.get("blockers") is Array:
			(n.get("blockers") as Array).append(bar)
	_refresh()


# switch buttons say ON when they are on, so the state is readable at a glance
func _refresh() -> void:
	for row in BUTTONS:
		if not row[2]:
			continue
		var b: Button = buttons[row[0]]
		var want: String = row[1] + (" ON" if is_on(row[0]) else "")
		if b.text != want:
			b.text = want
			b.modulate = Color(1.0, 0.85, 0.5) if is_on(row[0]) else Color.WHITE
