extends Node3D
# boot: loading screen, build the yard, go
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
var batched := 0
var load_log: Array = []   # tests read it
var boot_done := false


# chapter 0 to 0.68, dummy + ui to 0.74, shaders to 1
func _ready() -> void:
	quality = get_node_or_null("Quality") as Quality
	if quality == null:
		quality = Quality.new()
		quality.name = "Quality"
		add_child(quality)

	loading = LoadingScreen.new()
	add_child(loading)
	var hud := get_node_or_null("HUD")
	if hud != null:
		_show_hud(hud, false)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.teleport(_debug_spawn())
	rig.target = player
	rig.snap()
	await get_tree().process_frame

	await chapter.build(func(v: float) -> void: _progress(v * 0.68), _step)
	batched = StaticBatch.merge(chapter.junk_props(), chapter)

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
	print("JUNKYARD READY props=%d" % chapter.junk_props().size())
	var run := LevelRun.new()
	run.name = "LevelRun"
	add_child(run)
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
	var hud := get_node_or_null("HUD")
	if hud == null:
		hud = (load("res://scenes/ui/hud.tscn") as PackedScene).instantiate()
		hud.name = "HUD"
		add_child(hud)

	vignette = hud.get_node("Fx/Vignette") as TextureRect
	_tint_vignette(hud, chapter.theme_res().vignette)

	stick = hud.get_node("Controls/Stick") as FloatStick
	panel = hud.get_node("Controls/DebugPanel") as DebugPanel
	slash_input = hud.get_node("Controls/SlashInput") as SlashInput

	panel.sun = chapter.sun
	panel.setup(rig)
	panel.on_look_changed = chapter.apply_theme

	slash_input.slasher = slasher
	slash_input.stick = stick
	panel.quality = quality
	panel.setup_slash(slasher, spawner, stick)

	stick.blockers = panel.blockers()
	slash_input.blockers = panel.blockers()
	stick.set_enabled(not slasher.mode_b())

	_show_hud(hud, true)


func _show_hud(hud: Node, on: bool) -> void:
	hud.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	for layer in hud.get_children():
		if layer is CanvasLayer:
			(layer as CanvasLayer).visible = on


func _tint_vignette(hud: Node, k: float) -> void:
	var tint := Color(0.09, 0.05, 0.04)

	var corners := (hud.get_node("Fx/Vignette") as TextureRect).texture as GradientTexture2D
	var c_cols := PackedColorArray([
		Color(tint, 0.0), Color(tint, 0.0), Color(tint, 0.42 * k), Color(tint, 0.95 * k)])
	corners.gradient.colors = c_cols

	var bottom := (hud.get_node("Fx/Bottom") as TextureRect).texture as GradientTexture2D
	var b_cols := PackedColorArray([Color(tint, 0.0), Color(tint, 0.0), Color(tint, 0.38 * k)])
	bottom.gradient.colors = b_cols


func _query() -> String:
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("location.search", true)
		return str(q) if q != null else ""
	return ""


# ?at=x,z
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
	# ?stats=1
	if loading == null or not is_instance_valid(loading):
		if _stats_on < 0:
			_stats_on = 1 if _query().contains("stats=1") else 0
		_stats_t += delta
		if _stats_on == 1 and _stats_t > 2.0:
			_stats_t = 0.0
			print("STATS draw_calls=%d triangles=%d fps=%d quality=%s scale=%.2f" % [
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				Engine.get_frames_per_second(), Quality.label(), Quality.scale])


# ?demo=slash
func _demo_slash() -> void:
	if _query().contains("line="):
		_demo_line()
		return
	var d := spawner.dummy
	if d == null:
		return

	# &zoom=6 &pitch=40 &clean=1
	if _query().contains("zoom="):
		rig.settings.distance = _query_num("zoom", rig.settings.distance)
	if _query().contains("pitch="):
		rig.settings.pitch = _query_num("pitch", rig.settings.pitch)
	rig.apply()
	if _query().contains("clean=1"):
		var hud := get_node_or_null("HUD")
		if hud != null:
			for layer in hud.get_children():
				if layer is CanvasLayer:
					(layer as CanvasLayer).visible = false
		var waves := get_node_or_null("WaveDirector")
		if waves != null:
			waves.set_process(false)
		for e in get_tree().get_nodes_in_group("enemy"):
			var brain := e.get_node_or_null("RobotAttack")
			if brain != null:
				brain.queue_free()

	var dpos := d.global_position   # dummy may be gone after the cut

	# &front=1
	var side := -1.6 if _query().contains("front=1") else 1.6
	player.teleport(d.global_position + Vector3(0.0, 0, side))
	rig.snap()
	for i in 20:
		await get_tree().physics_frame
	var cam := rig.cam
	var a := cam.unproject_position(d.global_position + Vector3(1.6, 0, 0.3))
	var b := cam.unproject_position(d.global_position + Vector3(-1.6, 0, 0.0))

	# &nogoo=1 &notrail=1 &noimpact=1 &trail=0.6
	if _query().contains("nogoo=1"):
		slasher.settings.goo_amount = 0.0
	if _query().contains("notrail=1"):
		slasher.trail.visible = false
	if _query().contains("noimpact=1"):
		slasher.set_meta("no_impact", true)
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
	slasher.release(b)

	# &after=N
	var after := 0
	for i in 120:
		await get_tree().physics_frame
		if hit[0] > 0:
			after += 1
			if after >= int(_query_num("after", 5.0)):
				break

	print("DEMO cuts=%d kills=%d state=%d" % [slasher.cuts, slasher.kills, slasher.state])
	slasher.juice.process_mode = Node.PROCESS_MODE_DISABLED
	Engine.time_scale = 0.0001   # not 0, a zero step blows resting debris up

	# &cam=x,y,z &look=x,y,z &fov=55, relative to where the dummy stood
	if _query().contains("cam="):
		rig.set_process(false)
		rig.cam.global_position = dpos + _query_vec("cam", Vector3(2.0, 1.2, 1.4))
		rig.cam.look_at(dpos + _query_vec("look", Vector3(0.0, 0.9, 0.6)))
		rig.cam.fov = _query_num("fov", rig.cam.fov)
		print("DEMO keyart cam")


# ?demo=slash&line=near|mid|far|zig&at=N
func _demo_line() -> void:
	player.teleport(Vector3(-4.0, 0, 7.5))
	player.facing = 0.0
	if _query().contains("zoom="):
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
		var zz := [
			Vector3(-1.6, 0, -1.0), Vector3(-0.6, 0, -2.0), Vector3(0.2, 0, -0.9), Vector3(1.2, 0, -1.9)]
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
	print("DEMO line phase=%d state=%d s=%.2f/%.2f tip_err=%.3f off=%s w=%.2f" % [
		slasher.phase, slasher.state, slasher.swing_s, slasher.stroke.length,
		sp.tip_error if sp else -1.0, str(sp.root_off) if sp else "", sp.w if sp else 0.0])
	slasher.juice.process_mode = Node.PROCESS_MODE_DISABLED
	Engine.time_scale = 0.0001


func _query_vec(key: String, def: Vector3) -> Vector3:
	var q := _query()
	var i := q.find(key + "=")
	if i < 0:
		return def
	var parts := q.substr(i + key.length() + 1).split("&")[0].split(",")
	if parts.size() != 3:
		return def
	return Vector3(parts[0].to_float(), parts[1].to_float(), parts[2].to_float())


func _query_num(key: String, def: float) -> float:
	var q := _query()
	var i := q.find(key + "=")
	if i < 0:
		return def
	return q.substr(i + key.length() + 1).split("&")[0].to_float()


# ?demo=clang &target=car|barrel
func _demo_clang() -> void:
	var q := _query()
	var target := "Crate_A"
	if q.contains("target=car"):
		target = "Car2"
	elif q.contains("target=barrel"):
		target = "BarrelPush4"
	var prop := chapter.prop(target) as JunkProp
	if prop == null:
		print("DEMO clang: no %s" % target)
		return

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
		print("DEMO clang target=%s bounces=%d prop=%s state=%d top=%.2f" % [
			target, slasher.bounces - b0, hit.name if hit != null else "-", slasher.state,
			slasher.top_height(prop.body)])

		# &freeze=N &repeat=1
		if q.contains("freeze="):
			for i in int(_query_num("freeze", 4.0)):
				await get_tree().physics_frame
			slasher.juice.process_mode = Node.PROCESS_MODE_DISABLED
			Engine.time_scale = 0.0001
			return
		if not q.contains("repeat=1"):
			return
		await get_tree().create_timer(2.0).timeout


# [spot, forward, side, how far to the side the line starts]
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

	# 8 directions, first clear one wins
	for k in 8:
		var ang := TAU * k / 8.0
		var u := Vector3(sin(ang), 0, cos(ang))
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


func _body_box(prop: JunkProp) -> AABB:
	var box := AABB(prop.global_position, Vector3.ZERO)
	for c in prop.body.get_children():
		var cs := c as CollisionShape3D
		if cs != null and cs.shape != null:
			box = box.merge(cs.global_transform * Slasher._shape_aabb(cs.shape))
	return box
