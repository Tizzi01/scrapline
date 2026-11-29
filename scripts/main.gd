extends Node3D
## Boot flow: loading screen to build the Junkyard chapter to walk around.
## The scene (res://scenes/main.tscn) holds the chapter, the player and the camera rig as nodes,.
## So each can be swapped in the editor. This script only adds the UI layers and runs the steps.

@onready var chapter: JunkyardChapter = $Junkyard
@onready var player: Player = $Player
@onready var rig: CamRig = $CamRig
@onready var spawner: DummySpawner = $Dummies
@onready var slasher: Slasher = $Slash

var loading: LoadingScreen
var stick: FloatStick
var panel: DebugPanel
var vignette: TextureRect
var slash_input: SlashInput
var quality: Quality
var batched := 0           ## Props merged by StaticBatch.
var load_log: Array = []   ## [step, progress] pairs as they really happened (tests).
var boot_done := false     ## True once the loading screen starts to fade (everything built and warmed).




## Loading is HONEST: the bar only moves when a real step is done.
## 0.00 - 0.68 the chapter: lighting, ground, then the props in time slices.
## 0.68 - 0.74 the dummy (built and placed) and the UI.
## 0.74 - 1.00 shader warm-up: each material drawn once, a few per frame (ShaderWarm).
func _ready() -> void:
	quality = Quality.new()
	quality.name = "Quality"
	add_child(quality)
	loading = LoadingScreen.new()
	add_child(loading)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.teleport(_debug_spawn())
	rig.target = player
	rig.snap()
	await get_tree().process_frame
	await chapter.build(func(v: float) -> void: _progress(v * 0.68), _step)
	# Fewer draw calls: the solid props' meshes merged into a few chunks (originals hidden).
	batched = StaticBatch.merge(chapter.layout_root, chapter)
	_step("WAKING THE DUMMY")
	spawner.start()
	_build_ui()
	player.stick = stick
	_progress(0.74)
	await get_tree().process_frame
	_step("WARMING SHADERS")
	await ShaderWarm.run(self, rig.cam, _progress, 0.74, 1.0)
	player.process_mode = Node.PROCESS_MODE_INHERIT
	if _query().contains("outline=0"):
		panel.set_outline(false)
	if _query().contains("mode=b"):
		panel.set_mode(1)
	print("JUNKYARD READY props=%d" % chapter.layout_root.get_child_count())
	boot_done = true
	await loading.finish()
	if _query().contains("demo=slash"):
		_demo_slash()
	elif _query().contains("demo=clang"):
		_demo_clang()


func _progress(v: float) -> void:
	loading.set_progress(v)
	load_log.append(["p", v])


func _step(name: String) -> void:
	loading.set_step(name)
	load_log.append(["s", name])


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
	slash_input = SlashInput.new()
	slash_input.name = "SlashInput"
	hud.add_child(slash_input)
	hud.move_child(slash_input, 0)
	slash_input.slasher = slasher
	slash_input.stick = stick
	panel.quality = quality
	panel.setup_slash(slasher, spawner, stick)
	stick.blockers = panel.blockers()
	slash_input.blockers = panel.blockers()
	stick.set_enabled(not slasher.mode_b())


## Web debug: index.html?at=x,z starts the player at that spot, ?outline=0 starts with OUTLINE OFF,.
## ?stats=1 prints draw calls and triangles to the browser console, ?mode=b starts in ONE FINGER,.
## ?demo=slash plays a scripted swing through the dummy and freezes mid-slash (for screenshots),.
## ?demo=clang swings into a crate (bounce, sparks, stun; &freeze=N freezes and frames after the clang).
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
			print("STATS draw_calls=%d triangles=%d fps=%d quality=%s scale=%.2f" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), Engine.get_frames_per_second(), Quality.label(), Quality.scale])


## ?demo=slash: a scripted stroke through the dummy, frozen a few frames after the first cut so the.
## Trail, the goo and the flying part are all on screen (screenshots).
func _demo_slash() -> void:
	if _query().contains("line="):
		_demo_line()
		return
	var d := spawner.dummy
	if d == null:
		return
	player.teleport(d.global_position + Vector3(0.0, 0, 1.6))
	rig.snap()
	for i in 20:
		await get_tree().physics_frame
	var cam := rig.cam
	var a := cam.unproject_position(d.global_position + Vector3(1.6, 0, 0.3))
	var b := cam.unproject_position(d.global_position + Vector3(-1.6, 0, 0.0))
	# Dev switches to isolate effects: &nogoo=1 &notrail=1 &noimpact=1.
	if _query().contains("nogoo=1"):
		slasher.settings.goo_amount = 0.0
	if _query().contains("notrail=1"):
		slasher.trail.visible = false
	if _query().contains("noimpact=1"):
		slasher.set_meta("no_impact", true)
	# &trail=0.6: a longer trail for screenshots (headless browsers render at a few fps, so a 0.13 s.
	# Trail is gone before the frame is captured).
	if _query().contains("trail="):
		slasher.settings.trail_time = _query_num("trail", slasher.settings.trail_time)
	print("DEMO fps=%d" % Engine.get_frames_per_second())
	var hit := [0]
	slasher.cut.connect(func(_d: CyborgDummy, _r: String) -> void: hit[0] += 1)
	slasher.press(a)
	var n := 24
	for i in n + 1:
		slasher.drag(a.lerp(b, float(i) / n))
		await get_tree().physics_frame
	slasher.release(b)   # DRAW THEN RELEASE: the swing starts on the lift.
	var after := 0
	for i in 120:
		await get_tree().physics_frame
		if hit[0] > 0:
			after += 1
			if after >= int(_query_num("after", 5.0)):
				break
	print("DEMO cuts=%d kills=%d state=%d" % [slasher.cuts, slasher.kills, slasher.state])
	slasher.juice.process_mode = Node.PROCESS_MODE_DISABLED
	Engine.time_scale = 0.0001   # (not 0: physics with a zero step can blow resting debris up).


## ?demo=slash&line=near|mid|far|zig&at=N: draw that line around Hinge in open ground, release, and.
## Freeze and physics frames after the lift (to look at the body pose mid-swing).
func _demo_line() -> void:
	player.teleport(Vector3(-4.0, 0, 7.5))
	player.facing = 0.0
	if _query().contains("zoom="):   # &zoom=8: a closer camera (m) to look at the pose.
		rig.settings.distance = _query_num("zoom", rig.settings.distance)
		rig.apply()
	rig.snap()
	for i in 30:
		await get_tree().physics_frame
	var q := _query()
	var r := slasher.settings.ring_radius
	var pts: Array[Vector3] = []
	if q.contains("line=near"):
		for i in 13:
			pts.append(Vector3(lerpf(-1.1, 1.1, i / 12.0), 0, -0.45))
	elif q.contains("line=far"):
		for i in 15:
			var a := deg_to_rad(lerpf(-60.0, -140.0, i / 14.0))
			pts.append(Vector3(cos(a), 0, sin(a)) * r * 0.88)
	elif q.contains("line=zig"):
		var zz := [Vector3(-1.6, 0, -1.0), Vector3(-0.6, 0, -2.0), Vector3(0.2, 0, -0.9), Vector3(1.2, 0, -1.9)]
		for k in zz.size() - 1:
			for i in 6:
				pts.append((zz[k] as Vector3).lerp(zz[k + 1], i / 5.0))
	else:
		for i in 15:
			var a := deg_to_rad(lerpf(-160.0, -30.0, i / 14.0))
			pts.append(Vector3(cos(a), 0, sin(a)) * 1.5)
	var h := player.global_position
	var cam := rig.cam
	slasher.press(cam.unproject_position(h + pts[0]))
	for p in pts:
		slasher.drag(cam.unproject_position(h + p))
		await get_tree().physics_frame
	slasher.release(cam.unproject_position(h + pts[pts.size() - 1]))
	var n := int(_query_num("at", 8.0))
	for i in n:
		await get_tree().physics_frame
	var sp := slasher.pose()
	print("DEMO line phase=%d state=%d s=%.2f/%.2f tip_err=%.3f off=%s w=%.2f" % [slasher.phase, slasher.state, slasher.swing_s, slasher.stroke.length, sp.tip_error if sp else -1.0, str(sp.root_off) if sp else "", sp.w if sp else 0.0])
	slasher.juice.process_mode = Node.PROCESS_MODE_DISABLED
	Engine.time_scale = 0.0001


func _query_num(key: String, def: float) -> float:
	var q := _query()
	var i := q.find(key + "=")
	if i < 0:
		return def
	return q.substr(i + key.length() + 1).split("&")[0].to_float()


## ?demo=clang: a scripted DRAW THEN RELEASE swing into Crate_A. The blade bounces off (sparks,.
## Flash, hit-stop, stun, dizzy stars). &target=car (Car2, the island wreck) or &target=barrel.
## (BarrelPush4) swings into that tall prop instead, from a side where nothing else is in the way. &freeze=N freezes and physics.
## Frames after the clang (screenshots); &repeat=1 swings again every 2 s (to watch it live); without.
## Them the game goes on normally.
func _demo_clang() -> void:
	var q := _query()
	var target := "Crate_A"
	if q.contains("target=car"):
		target = "Car2"
	elif q.contains("target=barrel"):
		target = "BarrelPush4"
	var prop := chapter.layout_root.get_node_or_null(target) as JunkProp
	if prop == null:
		print("DEMO clang: no %s" % target)
		return
	# The line: 1.6 m in front of Hinge, starting beside the prop in the open and sweeping into it.
	var plan := _demo_approach(prop, target == "Crate_A")
	var h0: Vector3 = plan[0]
	var fwd: Vector3 = plan[1]
	var side: Vector3 = plan[2]
	var reach: float = plan[3]
	while true:
		player.teleport(h0)
		player.facing = Slasher.yaw_of(fwd)
		rig.snap()
		for i in 30:
			await get_tree().physics_frame
		var h := player.global_position
		var cam := rig.cam
		var b0 := slasher.bounces
		var a := h + fwd * 1.6 - side * reach
		var b := h + fwd * 1.6 + side * 1.6
		slasher.press(cam.unproject_position(a))
		for i in 13:
			slasher.drag(cam.unproject_position(a.lerp(b, i / 12.0)))
			await get_tree().physics_frame
		slasher.release(cam.unproject_position(b))
		for i in 90:
			await get_tree().physics_frame
			if slasher.bounces > b0:
				break
		var hit: Node = slasher.last_clang.get("prop") if slasher.bounces > b0 else null
		print("DEMO clang target=%s bounces=%d prop=%s state=%d top=%.2f" % [target, slasher.bounces - b0, hit.name if hit != null else "-", slasher.state, slasher.top_height(prop.body)])
		if q.contains("freeze="):
			for i in int(_query_num("freeze", 4.0)):
				await get_tree().physics_frame
			slasher.juice.process_mode = Node.PROCESS_MODE_DISABLED
			Engine.time_scale = 0.0001
			return
		if not q.contains("repeat=1"):
			return
		await get_tree().create_timer(2.0).timeout


## Where Hinge stands for the clang demo: [hero spot, forward, side, how far to the side the line.
## Starts]. Tries 8 directions around the prop and keeps one where his spot is clear and nothing but.
## The prop is between the start of the line and the prop.
func _demo_approach(prop: JunkProp, simple: bool) -> Array:
	var c := prop.global_position
	c.y = 0.0
	if simple:
		return [c + Vector3(0, 0, 1.9), Vector3.FORWARD, Vector3.RIGHT, 1.6]
	var box := _body_box(prop)
	var half := maxf(box.size.x, box.size.z) * 0.5
	var space := get_world_3d().direct_space_state
	var ex: Array[RID] = [player.get_rid()]
	var best := []
	for k in 8:
		var ang := TAU * k / 8.0
		var u := Vector3(sin(ang), 0, cos(ang))          # From the prop toward Hinge.
		var fwd := -u
		var side := Vector3(-fwd.z, 0, fwd.x)
		var reach := clampf(half * 0.6 + 0.6, 1.2, 2.0)
		var h := c + u * (half * 0.55 + 1.6)
		var start := h + fwd * 1.6 - side * reach + Vector3.UP * 0.7
		var q := PhysicsShapeQueryParameters3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.6
		q.shape = sph
		q.transform = Transform3D(Basis(), h + Vector3.UP * 0.8)
		q.exclude = ex
		if not space.intersect_shape(q, 1).is_empty():
			continue
		q.transform = Transform3D(Basis(), start)
		sph.radius = 0.3
		if not space.intersect_shape(q, 1).is_empty():
			continue
		var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, c + Vector3.UP * 0.7, 1, ex))
		if r.is_empty() or Slasher.junk_of(r["collider"]) != prop:
			continue
		best = [h, fwd, side, reach]
		break
	if best.is_empty():
		return [c + Vector3(0, 0, half + 1.6), Vector3.FORWARD, Vector3.RIGHT, 1.9]
	return best


## The world box of a prop's collision shapes.
func _body_box(prop: JunkProp) -> AABB:
	var box := AABB(prop.global_position, Vector3.ZERO)
	for c in prop.body.get_children():
		var cs := c as CollisionShape3D
		if cs != null and cs.shape != null:
			box = box.merge(cs.global_transform * Slasher._shape_aabb(cs.shape))
	return box
