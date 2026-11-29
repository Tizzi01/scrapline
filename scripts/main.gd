extends Node3D
## Boot flow: loading screen to build the Junkyard chapter to walk around.
## The scene (res://scenes/main.tscn) holds the chapter, the player and the camera rig as nodes,.
## So each can be swapped in the editor. This script only adds the UI layers and runs the steps.

@onready var chapter: JunkyardChapter = $Junkyard
@onready var player: Player = $Player
@onready var rig: CamRig = $CamRig

var loading: LoadingScreen
var stick: FloatStick
var panel: DebugPanel
var vignette: TextureRect




func _ready() -> void:
	loading = LoadingScreen.new()
	add_child(loading)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.teleport(_debug_spawn())
	rig.target = player
	rig.snap()
	await get_tree().process_frame
	await chapter.build(loading.set_progress)
	_build_ui()
	player.stick = stick
	player.process_mode = Node.PROCESS_MODE_INHERIT
	# A couple of frames behind the loading screen so shaders compile before it fades.
	for i in 3:
		await get_tree().process_frame
	if _query().contains("outline=0"):
		panel.set_outline(false)
	print("JUNKYARD READY props=%d" % chapter.layout_root.get_child_count())
	await loading.finish()


func _build_ui() -> void:
	var fx := CanvasLayer.new()
	fx.layer = 1
	add_child(fx)
	# Vignette: a radial gradient texture (dark warm corners, a darker bottom), no custom shader.
	var vg := Gradient.new()
	var k := chapter.theme_res().vignette
	var tint := Color(0.09, 0.05, 0.04)
	vg.offsets = PackedFloat32Array([0.0, 0.42, 0.72, 1.0])
	vg.colors = PackedColorArray([Color(tint, 0.0), Color(tint, 0.0), Color(tint, 0.42 * k), Color(tint, 0.95 * k)])
	var gt := GradientTexture2D.new()
	gt.gradient = vg
	gt.width = 128
	gt.height = 256
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.45)
	gt.fill_to = Vector2(1.0, 0.95)
	vignette = TextureRect.new()
	vignette.texture = gt
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(vignette)
	# Darker bottom (where the thumbs are; ART_EYE: dark bottom, dark corners).
	var bg := Gradient.new()
	bg.offsets = PackedFloat32Array([0.0, 0.72, 1.0])
	bg.colors = PackedColorArray([Color(tint, 0.0), Color(tint, 0.0), Color(tint, 0.38 * k)])
	var bt := GradientTexture2D.new()
	bt.gradient = bg
	bt.width = 4
	bt.height = 128
	bt.fill_from = Vector2(0.5, 0.0)
	bt.fill_to = Vector2(0.5, 1.0)
	var bottom := TextureRect.new()
	bottom.texture = bt
	bottom.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bottom.stretch_mode = TextureRect.STRETCH_SCALE
	bottom.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(bottom)
	var hud := CanvasLayer.new()
	hud.layer = 5
	add_child(hud)
	stick = FloatStick.new()
	stick.name = "Stick"
	hud.add_child(stick)
	panel = DebugPanel.new()
	panel.name = "DebugPanel"
	hud.add_child(panel)
	panel.sun = chapter.sun
	panel.setup(rig)
	panel.on_look_changed = chapter.apply_theme
	stick.blockers = panel.blockers()


## Web debug: index.html?at=x,z starts the player at that spot, ?outline=0 starts with OUTLINE OFF,.
## ?stats=1 prints draw calls and triangles to the browser console.
func _query() -> String:
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("location.search", true)
		return str(q) if q != null else ""
	return ""


func _debug_spawn() -> Vector3:
	var q := _query()
	var i := q.find("at=")
	if i >= 0:
		var parts := q.substr(i + 3).split("&")[0].split(",")
		if parts.size() == 2:
			return Vector3(parts[0].to_float(), 0.0, parts[1].to_float())
	return chapter.spawn


var _stats_t := 0.0
var _stats_on := -1


func _process(delta: float) -> void:
	# Web debug: ?stats=1 prints draw calls / triangles to the browser console every 2 s.
	if loading == null or not is_instance_valid(loading):
		if _stats_on < 0:
			_stats_on = 1 if _query().contains("stats=1") else 0
		_stats_t += delta
		if _stats_on == 1 and _stats_t > 2.0:
			_stats_t = 0.0
			print("STATS draw_calls=%d triangles=%d fps=%d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), Engine.get_frames_per_second()])
