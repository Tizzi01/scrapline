class_name AdminPanel
extends Node
# playground admin bar

@export var spawn_distance := 4.0

# [id, label, is a switch]
const BUTTONS := [
	["spawn", "SPAWN 1", false],
	["spawn4", "SPAWN 4", false],
	["clear", "CLEAR", false],
	["weapon", "WEAPON", false],
	["od", "OVERDRIVE", false],
	["heal", "HEAL", false],
	["waves", "WAVES", true],
	["god", "GOD", true],
	["free", "FREE CD", true],
	["hold", "FREEZE", true],
	["slow", "SLOW", true],
	["home", "RESPAWN", false],
	["hook", "HOOK", true],
	["hurt", "HURT", false],
	["light", "LIGHT", true],
	["die", "DIE", false],
	["grid", "GRID", true],
	["floor", "FLOOR", false],
	["cam", "CAM", true],
	["sfx", "SOUNDS", false],
	["boss", "BOSS", false],
	["lobby", "LOBBY", false],
]

const SOUND_TOUR := ["swing", "cut", "kill", "clang", "hurt", "die", "spawn", "levelup", "tap",
	"power_stop", "power_step", "power_vortex", "power_nuke", "power_slam", "power_bolt", "power_rage",
	"power_warp", "power_void", "power_shield", "vent_blast", "vent_warn", "molten", "hook",
	"orb", "combo", "overdrive", "callout", "powerlevel", "footstep", "swing_loop"]

const HOOK_SCENE := "res://props/crane_hook.tscn"
const BOSS_SCENE := "res://props/junk_boss.tscn"
const GRID_SHADER := "res://art/shaders/playground_grid.gdshader"
const FREE_CAM := preload("res://scripts/playground/free_cam.gd")

# floor colour, sky colour
const FLOORS := [
	[Color(0.93, 0.93, 0.92), Color(0.94, 0.94, 0.93)],   # white, the default
	[Color(0.55, 0.56, 0.58), Color(0.62, 0.63, 0.66)],   # grey
	[Color(0.16, 0.16, 0.18), Color(0.10, 0.10, 0.12)],   # dark
]

var waves_on := false
var bar: PanelContainer
var buttons := {}
var hook: CraneHook
var light: SpotLight3D
var grid_on := false
var floor_step := 0
var free_cam: Node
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
		"weapon":
			var p := get_tree().current_scene.get_node_or_null("Player")
			if p != null:
				Loadout.picked = wrapi(Loadout.picked + 1, 0, 4)   # the yard lets you try the locked ones too
				p.pivot.model.call("go_weapon", Loadout.picked)
		"lobby":
			get_tree().change_scene_to_file("res://scenes/menu.tscn")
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
		"sfx":
			sound_tour()
		"boss":
			spawn_boss()
	_refresh()


func sound_tour() -> void:
	Sfx.enabled = true
	var b: Button = buttons["sfx"]
	for n in SOUND_TOUR:
		if not Sfx.everything and not Sfx.LIVE.has(n):
			continue
		b.text = n.trim_prefix("power_").to_upper()
		Sfx.play(self, n)
		await get_tree().create_timer(1.1, true, false, true).timeout
	b.text = "SOUNDS"


func spawn_one() -> void:
	var scene := Power.scene_of(self)
	var spawner := scene.get_node_or_null("Dummies") as DummySpawner
	var player := scene.get_node_or_null("Player") as Node3D
	if spawner == null or player == null:
		return
	var a := randf() * TAU
	var at := player.global_position + Vector3(sin(a), 0.0, cos(a)) * spawn_distance
	# spawn_walker shifts 4 m toward -z, undo that
	spawner.spawn_walker(at + Vector3(0, 0, 4.0))


func heal() -> void:
	var scene := Power.scene_of(self)
	var health := scene.get_node_or_null("Player/HingeHealth") as HingeHealth
	if health == null or not health.alive:
		return
	health.hp = health.settings.max_hp
	health.changed.emit(health.hp, health.settings.max_hp)


func hurt() -> void:
	var scene := Power.scene_of(self)
	var health := scene.get_node_or_null("Player/HingeHealth") as HingeHealth
	if health == null or not health.alive:
		return
	health.invuln = 0.0
	health.take_hit(1, Vector3(0, 0, 1))


func die() -> void:
	var scene := Power.scene_of(self)
	var health := scene.get_node_or_null("Player/HingeHealth") as HingeHealth
	if health == null or not health.alive:
		return
	health.invuln = 0.0
	health.take_hit(health.hp, Vector3(0, 0, 1))


# ambient goes down while its on or the shadows dont read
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


func respawn() -> void:
	var scene := Power.scene_of(self)
	var player := scene.get_node_or_null("Player") as Player
	var chapter := scene.get_node_or_null("Junkyard") as JunkyardChapter
	if player == null or chapter == null:
		return
	player.teleport(chapter.spawn)
	heal()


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
		b.custom_minimum_size = Vector2(102, 58)   # 79 x 44 was too small to read
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", UIStyle.bold())
		b.add_theme_font_size_override("font_size", 18)
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.25, 0.5, 0.95, 0.5)
		st.set_corner_radius_all(6)
		b.add_theme_stylebox_override("normal", st)
		var lit := st.duplicate()
		lit.bg_color = Color(0.4, 0.65, 1.0, 0.65)
		b.add_theme_stylebox_override("hover", lit)
		b.add_theme_stylebox_override("pressed", lit)
		b.pressed.connect(press.bind(row[0]))
		grid.add_child(b)
		buttons[row[0]] = b

	layer.add_child(bar)

	# big one under the hearts, same spot as in a level
	var back := Button.new()
	back.name = "Back"
	back.text = "LOBBY"
	back.theme = UIStyle.gui_theme()
	back.custom_minimum_size = Vector2(200, 90)
	back.offset_left = 16
	back.offset_top = 200
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(press.bind("lobby"))
	layer.add_child(back)

	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.anchor_top = 0.0
	bar.anchor_bottom = 0.0
	bar.offset_left = -439.0
	bar.offset_right = 439.0
	bar.offset_top = 30.0
	bar.offset_bottom = 30.0
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_END

	# taps on the bar must not swing the blade
	var scene := Power.scene_of(self)
	for path in ["HUD/Controls/Stick", "HUD/Controls/SlashInput"]:
		var n := scene.get_node_or_null(path)
		if n != null and n.get("blockers") is Array:
			(n.get("blockers") as Array).append(bar)
			(n.get("blockers") as Array).append(back)
	_refresh()


func _refresh() -> void:
	for row in BUTTONS:
		if not row[2]:
			continue
		var b: Button = buttons[row[0]]
		var want: String = row[1] + (" ON" if is_on(row[0]) else "")
		if b.text != want:
			b.text = want
			b.modulate = Color(1.0, 0.85, 0.5) if is_on(row[0]) else Color.WHITE


func spawn_boss() -> void:
	var scene := Power.scene_of(self)
	var player := scene.get_node_or_null("Player") as Node3D
	if player == null:
		return
	var boss := (load(BOSS_SCENE) as PackedScene).instantiate() as JunkBoss
	boss.name = "JunkBoss"
	scene.add_child(boss)
	boss.global_position = Vector3(player.global_position.x, 0.0, player.global_position.z - 7.0)
