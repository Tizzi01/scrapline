extends Node
# headless tests, prints PASS / FAIL per test, exit code 0 = all passed, 1 = something failed
# run: "<godot console exe>" --headless --path . --fixed-fps 60 res://tests/tests.tscn

var passed := 0
var failed := 0
var main: Node
var chapter: JunkyardChapter
var player: Player
var rig: CamRig
const R := 0.38   # player radius (scenes/player.tscn)


func _ready() -> void:
	# boot the real main scene
	Progress.save_enabled = false   # main now has progression, never touch the real save
	Player.ensure_actions()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	chapter = main.get_node("Junkyard")
	player = main.get_node("Player")
	rig = main.get_node("CamRig")

	# wait for the loading screen to finish (90 s max)
	var t_boot := Time.get_ticks_msec()
	while not chapter.is_built or main.get("panel") == null or not main.get("boot_done"):
		await get_tree().process_frame
		if Time.get_ticks_msec() - t_boot > 90000:
			print("FAIL boot never finished (script error in main?)")
			get_tree().quit(1)
			return
	for i in 10:
		await get_tree().physics_frame

	# step 1: the yard
	_test_baked_scenes()
	check("theme loads and OUTLINE ON is the default",
		JunkTheme.get_default().resource_path == "res://themes/junkyard.tres" and Looks.outline_on
		and Looks.solid().next_pass != null
		and Looks.solid().diffuse_mode == BaseMaterial3D.DIFFUSE_TOON,
		"path=%s on=%s" % [JunkTheme.get_default().resource_path, Looks.outline_on])
	await _test_fence_orientation()
	await _test_wall_blocks()
	await _test_crate_blocks()
	await _test_low_crate_isolated()
	await _test_random_walk_never_overlaps()
	await _test_push_barrel()
	_test_camera_presets()
	await _test_keyboard_moves()
	await _test_joystick_moves()
	_test_copy_text()
	_test_outline_width()
	_test_prop_models()
	_test_prop_colours()
	_test_decals()
	await _test_hero()
	_test_open_layout()
	await _test_shadows_stable()

	# step 2: the slash
	_test_loading_honest()
	_test_ground_calm()
	_test_slash_settings()
	_test_panel_reset_and_hints()
	await _test_slash_mode_a()
	await _test_tip_trace()
	await _test_swing_style()
	await _test_live_style()
	await _test_swing_pose()
	_test_impact_and_quality()
	await _test_part_detach()
	await _test_kill_and_respawn()
	await _test_slash_mode_b()
	await _test_walker()
	await _test_katana()

	# junk cannot be cut: bounce, clang, stun
	_test_clang_settings()
	await _test_clang_crate()
	await _test_clang_input_ignored()
	await _test_clang_dummy_then_barrel()
	await _test_clang_tyre()
	await _test_clang_tyre_stack()
	await _test_clang_low_swing()
	await _test_clang_no_tunnel()

	# far cuts: dash out, cut, dash back
	await _test_far_cut()

	print("TESTS: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


# the editor-first scenes: what you see in Godot is what the game loads
func _test_baked_scenes() -> void:
	# the level file itself holds the props as saved nodes (not built from another scene)
	var yard := load("res://scenes/chapters/junkyard.tscn") as PackedScene
	var st := yard.get_state()
	var saved := {}
	for i in st.get_node_count():
		saved[String(st.get_node_path(i)).trim_prefix("./")] = true
	var want := ["Lighting/Sky", "Lighting/Sun", "Ground", "Ground/OilPuddles", "Walls", "Fences/FenceNorth",
		"Props/Crate_A", "Props/Car1", "Props/BarrelPush4", "Spawns/PlayerSpawn", "Spawns/DummySpawn"]
	var missing := want.filter(func(p: String) -> bool: return not saved.has(p))
	check("junkyard.tscn saves the level as real nodes (lighting, ground, fences, props, spawns)",
		missing.is_empty() and st.get_node_count() > 70,
		"nodes=%d missing=%s" % [st.get_node_count(), missing])

	# spawns come from the markers
	var mark := chapter.get_node("Spawns/PlayerSpawn") as Node3D
	var dmark := chapter.get_node("Spawns/DummySpawn") as Node3D
	var spawner := main.get_node("Dummies") as DummySpawner
	var spawn_ok := (chapter.spawn.is_equal_approx(mark.global_position)
		and spawner.spawn_point().is_equal_approx(dmark.global_position))
	check("player and dummy spawn at the Spawns markers", spawn_ok,
		"player=%s dummy=%s" % [chapter.spawn, spawner.spawn_point()])

	# every prop got built during the loading screen
	var unbuilt := chapter.junk_props().filter(func(p: JunkProp) -> bool: return p.body == null)
	check("every saved prop is built after loading",
		unbuilt.is_empty() and chapter.junk_props().size() > 40, "unbuilt=%d" % unbuilt.size())

	# HINGE, KAGE and the solver are saved nodes
	var hinge: Node = load("res://scenes/models/hinge.tscn").instantiate()
	var paths := ["Rig/HingeRig/Skeleton3D/SwordSocket/SwordModel",
		"Rig/HingeRig/Skeleton3D/SwingPose", "AnimationTree"]
	var hinge_ok := paths.all(func(p: String) -> bool: return hinge.get_node_or_null(p) != null)
	hinge.free()
	var pivot := player.get_node("ModelPivot")
	check("hinge.tscn holds the rig, KAGE on WeaponSocket.R, SwingPose and the AnimationTree; player.tscn shows him",
		hinge_ok and pivot.get_child_count() == 1 and pivot.get_child(0).name == "Hinge",
		"pivot kids=%d" % pivot.get_child_count())

	# camera, effects and HUD are saved nodes in main.tscn, nothing doubled up at runtime
	var fx := ["Slash/Juice", "Slash/Goo", "Slash/Trail", "Slash/Clang", "Slash/Ring",
		"Slash/StrokeLine", "Slash/DashLine", "CamRig/Camera", "HUD/Controls/Stick",
		"HUD/Controls/DebugPanel", "HUD/Controls/SlashInput", "Quality"]
	var fx_missing := fx.filter(func(p: String) -> bool: return main.get_node_or_null(p) == null)
	var one_cam := main.get_node("CamRig").get_child_count() == 1
	check("main.tscn: camera, effects, quality and HUD are real nodes (no copies made at runtime)",
		fx_missing.is_empty() and one_cam and main.get_node("Slash").get_child_count() >= 7,
		"missing=%s" % [fx_missing])


var _nan_reported := false


# one PASS / FAIL line, also prints the first NaN transform it finds (once)
func check(name: String, ok: bool, detail := "") -> void:
	if not _nan_reported and main != null:
		for c in main.find_children("*", "Node3D", true, false):
			if not (c as Node3D).global_transform.is_finite():
				_nan_reported = true
				print("NAN before check '%s': %s" % [name, c.get_path()])
				break
	if ok:
		passed += 1
		print("PASS ", name, ("  (" + detail + ")") if detail != "" else "")
	else:
		failed += 1
		print("FAIL ", name, "  ", detail)


# wait n physics frames
func steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


# hold the stick in dir for a while, then let go and settle
func drive(dir: Vector2, frames: int) -> void:
	player.use_override = true
	player.override_input = dir
	await steps(frames)
	player.override_input = Vector2.ZERO
	await steps(12)
	player.use_override = false


func _test_fence_orientation() -> void:
	var w := chapter.prop("FenceWest") as Node3D
	var n := chapter.prop("FenceNorth") as Node3D
	# the yard side of a fence run is its local +Z
	var ok_w := w.global_transform.basis.z.dot(Vector3.RIGHT) > 0.99
	var ok_n := n.global_transform.basis.z.dot(Vector3.BACK) > 0.99
	check("fence runs face into the yard", ok_w and ok_n,
		"west z=%s north z=%s" % [w.global_transform.basis.z, n.global_transform.basis.z])
	await steps(1)


func _test_wall_blocks() -> void:
	# clear lane at x = 3 up to the north fence
	player.teleport(Vector3(3.0, 0, -10.0))
	await steps(2)
	await drive(Vector2(0, -1), 150)
	var z := player.position.z
	var limit := -chapter.arena_size.y * 0.5 + R
	check("north wall blocks the player", z >= limit - 0.03 and z < limit + 0.25,
		"z=%.3f limit=%.3f" % [z, limit])

	# east wall
	player.teleport(Vector3(6.0, 0, 5.85))
	await steps(2)
	await drive(Vector2(1, 0), 150)
	var x := player.position.x
	var xl := chapter.arena_size.x * 0.5 - R
	check("east wall blocks the player", x <= xl + 0.03, "x=%.3f limit=%.3f" % [x, xl])
	check("height never changes against walls", absf(player.position.y) < 0.001, "y=%.4f" % player.position.y)


# distance from the player centre to the crate's box, in the crate's own space
func _crate_local_gap(crate: Node3D, size: float) -> float:
	var local := crate.global_transform.affine_inverse() * player.global_position
	var dx := absf(local.x) - size * 0.5
	var dz := absf(local.z) - size * 0.5
	if dx > 0.0 and dz > 0.0:
		return Vector2(dx, dz).length()
	return maxf(dx, dz)


func _test_crate_blocks() -> void:
	var crate := chapter.prop("Crate_A") as Node3D
	var size: float = crate.get("size")
	var c := crate.global_position
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(0.7, 0.7)]:
		var dir: Vector2 = d.normalized()
		player.teleport(Vector3(c.x - dir.x * 2.2, 0, c.z - dir.y * 2.2))
		await steps(2)
		await drive(dir, 120)
		var gap := _crate_local_gap(crate, size)
		check("crate blocks from %s" % dir, gap >= R - 0.04 and absf(player.position.y) < 0.001,
			"gap=%.3f y=%.4f" % [gap, player.position.y])


func _test_low_crate_isolated() -> void:
	# a crate only 0.4 m tall: the old game let you walk over boxes, this must never happen
	var crate_scene: PackedScene = load("res://props/crate.tscn")
	var low := crate_scene.instantiate() as Node3D
	low.set("size", 0.4)
	low.position = Vector3(-3.0, 0, 11.5)
	chapter.layout_root.add_child(low)
	await steps(2)

	# walk into it
	player.teleport(Vector3(-5.0, 0, 11.5))
	await steps(2)
	await drive(Vector2(1, 0), 120)
	var gap := _crate_local_gap(low, 0.4)
	check("a low 0.4 m crate still blocks (no stepping over)",
		gap >= R - 0.04 and player.position.x < -3.0,
		"gap=%.3f x=%.3f y=%.4f" % [gap, player.position.x, player.position.y])
	low.queue_free()
	await steps(2)


# what the player's cylinder (a bit slimmer) is inside of right now
func _overlaps() -> Array:
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CylinderShape3D.new()
	s.radius = R - 0.05
	s.height = 1.4
	q.shape = s
	q.transform = Transform3D(Basis(), player.global_position + Vector3(0, 0.8, 0))
	q.exclude = [player.get_rid()]
	var hits := space.intersect_shape(q, 8)
	var out := []
	for h in hits:
		var col: Object = h["collider"]
		out.append(col)
	return out


func _test_random_walk_never_overlaps() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	player.teleport(chapter.spawn)
	await steps(2)
	player.use_override = true
	var bad := 0
	var out_of_bounds := 0
	var worst := ""
	var hx := chapter.arena_size.x * 0.5 - R + 0.03
	var hz := chapter.arena_size.y * 0.5 - R + 0.03
	var dir := Vector2.RIGHT

	# new random direction every 45 frames
	for f in 60 * 40:
		if f % 45 == 0:
			dir = Vector2.from_angle(rng.randf_range(0.0, TAU))
		player.override_input = dir
		await get_tree().physics_frame
		var p := player.global_position
		if absf(p.x) > hx or absf(p.z) > hz or absf(p.y) > 0.001:
			out_of_bounds += 1
		var o := _overlaps()
		if not o.is_empty():
			bad += 1
			if worst == "":
				worst = "frame %d at %s inside %s" % [f, p, (o[0] as Node).get_parent().name]

	player.use_override = false
	player.override_input = Vector2.ZERO
	check("40 s random walk: never inside a prop", bad == 0, "bad frames=%d %s" % [bad, worst])
	check("40 s random walk: never leaves the yard or changes height", out_of_bounds == 0,
		"frames=%d" % out_of_bounds)


func _test_push_barrel() -> void:
	var holder := chapter.prop("BarrelPush4") as Node3D
	var body := holder.get_node("Body") as RigidBody3D
	check("pushable barrel is a RigidBody3D", body != null)
	if body == null:
		return
	var start := body.global_position
	player.teleport(Vector3(start.x + 1.6, 0, start.z))
	await steps(2)
	await drive(Vector2(-1, 0), 90)
	var moved := body.global_position.distance_to(start)
	check("walking into a barrel pushes it", moved > 0.3, "moved %.2f m" % moved)

	# put it back so later tests (the slash in open ground) do not swing into it
	body.global_position = start
	body.linear_velocity = Vector3.ZERO
	await steps(2)


func _test_camera_presets() -> void:
	var panel: DebugPanel = main.get("panel")
	for pair in [["TOP 90", 90.0], ["STEEP 70", 70.0], ["ARCHERO 55", 55.0]]:
		(panel.preset_buttons[pair[0]] as Button).pressed.emit()
		rig.apply()
		var want: float = pair[1]
		var got := rig.measured_pitch()
		check("preset %s sets pitch" % pair[0],
			absf(got - want) < 0.5 and absf(rig.settings.pitch - want) < 0.01,
			"camera looks %.2f deg down" % got)

	# slider drives the camera live
	var s := panel.sliders["pitch"] as FSlider
	s.set_from_ratio(1.0)
	check("pitch slider at max = 90 deg", absf(rig.measured_pitch() - 90.0) < 0.5,
		"%.2f" % rig.measured_pitch())
	(panel.preset_buttons["ARCHERO 55"] as Button).pressed.emit()
	check("default preset restored", absf(rig.settings.pitch - 55.0) < 0.01)


func _test_keyboard_moves() -> void:
	player.teleport(chapter.spawn)
	await steps(5)
	var x0 := player.position.x
	Input.action_press("move_right")
	await steps(30)
	Input.action_release("move_right")
	var dx := player.position.x - x0
	check("keyboard (D / right arrow) moves the player right", dx > 1.0, "dx=%.2f" % dx)

	# up
	var z0 := player.position.z
	Input.action_press("move_up")
	await steps(30)
	Input.action_release("move_up")
	await steps(15)
	var dz := player.position.z - z0
	check("keyboard (W / up arrow) moves the player up the screen", dz < -1.0, "dz=%.2f" % dz)

	# let go
	await steps(15)
	check("player stops after keys are released", player.velocity.length() < 0.2,
		"v=%.3f" % player.velocity.length())


func _test_joystick_moves() -> void:
	var stick: FloatStick = main.get("stick")
	player.teleport(chapter.spawn)
	await steps(5)
	var vp := stick.size
	var start := stick.base_center()
	check("joystick base sits in the bottom-left corner",
		start.x < vp.x * 0.3 and start.y > vp.y * 0.75, "base=%s vp=%s" % [start, vp])

	# touch down and drag up
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = start
	t.pressed = true
	stick.handle_event(t)
	var d := InputEventScreenDrag.new()
	d.index = 0
	d.position = start + Vector2(0, -stick.radius_px() * 0.9)
	stick.handle_event(d)
	check("joystick drag gives full output",
		stick.output.length() > 0.99 and stick.output.y < -0.99, "out=%s" % stick.output)
	var z0 := player.position.z
	await steps(30)
	var dz := player.position.z - z0
	check("joystick moves the player up the screen", dz < -1.0, "dz=%.2f" % dz)

	# dragging far past the rim: the base stays put (fixed stick), the output stays full
	d.position = start + Vector2(0, -stick.radius_px() * 3.0)
	stick.handle_event(d)
	check("joystick base stays fixed (never follows the thumb)",
		stick.base.distance_to(start) < 0.5 and stick.output.y < -0.99,
		"base=%s start=%s" % [stick.base, start])

	# tiny drag inside the dead zone = no movement
	d.position = start + Vector2(stick.radius_px() * 0.08, 0)
	stick.handle_event(d)
	check("joystick dead zone", stick.output == Vector2.ZERO, "out=%s" % stick.output)

	# let go
	t.pressed = false
	stick.handle_event(t)
	check("joystick release", not stick.active() and stick.output == Vector2.ZERO)

	# a touch on the right half (or far from the base) is not the joystick
	var t2 := InputEventScreenTouch.new()
	t2.index = 1
	t2.position = Vector2(vp.x * 0.8, vp.y * 0.75)
	t2.pressed = true
	var t2b := InputEventScreenTouch.new()
	t2b.index = 1
	t2b.position = Vector2(vp.x * 0.25, vp.y * 0.35)
	t2b.pressed = true
	check("right half / far touches do not grab the joystick",
		not stick.handle_event(t2) and not stick.handle_event(t2b) and not stick.active())

	# a touch on the CAMERA button is not the joystick
	var panel: DebugPanel = main.get("panel")
	var t3 := InputEventScreenTouch.new()
	t3.index = 2
	t3.position = panel.toggle.get_global_rect().get_center()
	t3.pressed = true
	var hit := stick.handle_event(t3)
	check("touches on the debug UI are ignored", not hit)
	if hit:
		stick.release()


func _test_copy_text() -> void:
	var panel: DebugPanel = main.get("panel")
	var txt := panel.copy_values_text()
	check("copy text (ARCHERO 55 is the default camera)",
		txt.begins_with("cam pitch=55 dist=19.0 fov=42 smooth=0.12"), txt)

	# outline toggle
	panel.set_outline(false)
	check("outline toggle off", not Looks.outline_on and Looks.solid().next_pass == null)
	panel.set_outline(true)
	check("outline toggle on", Looks.outline_on and Looks.solid().next_pass != null)


func _test_outline_width() -> void:
	var th := JunkTheme.get_default()
	check("theme outline is thin (0.02 to 0.04 m)",
		th.outline_width >= 0.02 and th.outline_width <= 0.04
		and absf(Looks.outline_width() - th.outline_width) < 0.0001,
		"theme=%.3f live=%.3f" % [th.outline_width, Looks.outline_width()])

	# LINE WIDTH slider
	var panel: DebugPanel = main.get("panel")
	var s := panel.sliders["outline_width"] as FSlider
	s.set_from_ratio(0.5)
	var w := Looks.outline_width()
	check("LINE WIDTH slider sets the outline live", absf(w - 0.04) < 0.0015, "w=%.3f" % w)
	check("copy text has the outline width", panel.copy_values_text().contains("width=%.3f" % w),
		panel.copy_values_text())
	Looks.set_outline_width(th.outline_width)
	panel.sync()

	# small props get a thinner line than big ones (multiplier in the vertex alpha)
	var a_crate := _mesh_alpha(chapter.prop("Crate_A"))
	var a_cont := _mesh_alpha(chapter.prop("ContainerRed"))
	check("outline scales with prop size", a_crate > 0.2 and a_crate < a_cont and a_cont <= 0.63,
		"crate=%.2f container=%.2f" % [a_crate, a_cont])

	# per-prop multiplier
	var c := chapter.prop("Crate_A") as JunkProp
	c.outline_scale = 2.0
	var a2 := _mesh_alpha(c)
	c.outline_scale = 1.0
	check("per-prop outline_scale multiplies it", absf(a2 - a_crate * 2.0) < 0.02,
		"x1=%.2f x2=%.2f" % [a_crate, a2])


# vertex alpha of a prop's mesh (the outline width multiplier)
func _mesh_alpha(n: Node) -> float:
	var jp := n as JunkProp
	var cols: PackedColorArray = jp.mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	return cols[0].a


func _test_prop_models() -> void:
	# every modelled part loads, and the solid props stay inside the triangle budget
	var budget := {
		"car_shell": ["car_a", "car_b", "car_flipped"], "tyre": ["tyre", "tyre_worn", "tyre_stack"],
		"oil_drum": ["drum", "drum_tipped"], "crate": ["crate", "crate_stack"], "bale": ["bale", "bale_b"],
		"scrap_heap": ["heap_a", "heap_b", "heap_c"], "container": ["container"],
		"fence_panel": ["fence_a", "fence_b", "fence_c"]}
	var bad := []
	var counts := []
	for f in budget:
		for part in budget[f]:
			var n := PropArt.tri_count(f, part)
			counts.append("%s=%d" % [part, n])
			if n < 150 or n > 1600:
				bad.append("%s/%s=%d" % [f, part, n])

	# the small parts just have to exist
	for pair in [["light_pole", "base"], ["light_pole", "shaft"], ["light_pole", "head"],
			["light_pole", "glass"], ["ground_decals", "a_oil"], ["ground_decals", "a_halo"],
			["ground_decals", "b_oil"], ["ground_decals", "stain_a"], ["ground_decals", "stain_b"],
			["ground_decals", "tracks"], ["scrap_heap", "bit_rim"]]:
		if PropArt.tri_count(pair[0], pair[1]) <= 0:
			bad.append("%s/%s missing" % pair)
	check("all prop models load, solid props 150-1600 triangles", bad.is_empty(),
		str(bad) if not bad.is_empty() else ", ".join(counts))

	# the slot data decodes cleanly: tyres are rubber with no rust, cars have glass, crates are wood
	var tyre := PropArt.part("tyre", "tyre")
	var rubber_only := true
	var rust_sum := 0.0
	for i in (tyre["slot"] as PackedInt32Array).size():
		rubber_only = rubber_only and tyre["slot"][i] == PropArt.RUBBER
		rust_sum += tyre["rust"][i]
	var car := PropArt.part("car_shell", "car_a")
	var has_glass := ((car["slot"] as PackedInt32Array).has(PropArt.GLASS)
		and (car["slot"] as PackedInt32Array).has(PropArt.MAIN))
	check("model slot data decodes (tyre = rubber, no rust; car has paint + glass)",
		rubber_only and rust_sum < 0.001 and has_glass,
		"rubber=%s rust=%.3f glass=%s" % [rubber_only, rust_sum, has_glass])

	# every solid prop in the layout is still ONE mesh with the shared material, and has collision
	var props := 0
	var ok := true
	var why := ""
	for n in chapter.junk_props():
		if n is JunkProp:
			props += 1
			var jp := n as JunkProp
			var meshes := 0
			for c in jp.body.get_children():
				if c is MeshInstance3D and (c as MeshInstance3D).material_override == Looks.solid():
					meshes += 1
			var shapes := jp.body.get_children().filter(func(c: Node) -> bool: return c is CollisionShape3D).size()
			if meshes != 1 or shapes < 1:
				ok = false
				why = "%s meshes=%d shapes=%d" % [jp.name, meshes, shapes]
	check("every prop: one shared-material mesh + collision", ok and props > 40,
		"props=%d %s" % [props, why])

	# the car collision box covers the model
	var car1 := chapter.prop("Car1") as JunkProp
	var box := car1.mesh_instance.mesh.get_aabb()
	var cs: CollisionShape3D
	for c in car1.body.get_children():
		if c is CollisionShape3D:
			cs = c
	var bs := (cs.shape as BoxShape3D).size
	check("car collision fits the model",
		bs.x > box.size.x - 0.4 and bs.z > box.size.z - 0.4 and bs.y > 0.9,
		"mesh=%s box=%s" % [box.size, bs])


# average vertex colour of a prop
func _avg_col(jp: JunkProp) -> Color:
	var cols: PackedColorArray = jp.mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var r := 0.0
	var g := 0.0
	var b := 0.0
	for c in cols:
		r += c.r
		g += c.g
		b += c.b
	var n := float(cols.size())
	return Color(r / n, g / n, b / n)


func _test_prop_colours() -> void:
	var scene: PackedScene = load("res://props/barrel.tscn")
	var bar := scene.instantiate() as JunkProp
	bar.variation = 7
	bar.paint = Color(0.3, 0.4, 0.6)
	bar.rust = 0.0
	chapter.layout_root.add_child(bar)

	# rust
	var clean := _avg_col(bar)
	bar.rust = 1.0
	var rusty := _avg_col(bar)
	check("rust amount turns the model toward rust", rusty.r - rusty.b > clean.r - clean.b + 0.05,
		"clean=%s rusty=%s" % [clean, rusty])

	# tint
	bar.rust = 0.0
	bar.tint = Color(0.5, 0.5, 0.5)
	var tinted := _avg_col(bar)
	check("tint darkens the main colour", tinted.b < clean.b * 0.85,
		"clean=%s tinted=%s" % [clean, tinted])
	bar.queue_free()


func _test_decals() -> void:
	var n := 0
	var ok := true
	for c in chapter.get_node("Ground/Decals").get_children():
		if c.get_script() == load("res://props/scripts/ground_decal.gd"):
			n += 1
			for k in c.get_children():
				if k is CollisionObject3D:
					ok = false
				if k is MeshInstance3D and ((k as MeshInstance3D).material_override != Looks.ground()
					or (k as MeshInstance3D).mesh.get_surface_count() != 1):
					ok = false
	check("ground decals: matte, one mesh, no collision", ok and n >= 4, "decals=%d" % n)


func _test_hero() -> void:
	var pivot := player.get_node("ModelPivot") as PlayerVisual
	var hero := pivot.model
	check("HINGE is the player model",
		hero != null and hero.has_method("set_move_amount") and hero.get("tree") != null,
		"model=%s" % hero)
	if hero == null or hero.get("tree") == null:
		return

	# clips
	var anim: AnimationPlayer = hero.get("anim")
	check("HINGE has Idle and Run clips, looping",
		anim.has_animation("Idle") and anim.has_animation("Run")
		and anim.get_animation("Run").loop_mode == Animation.LOOP_LINEAR)

	# idle -> run -> idle blend
	var tree: AnimationTree = hero.get("tree")
	player.teleport(chapter.spawn)
	await steps(30)
	var idle_b: float = tree.get("parameters/blend/blend_amount")
	player.use_override = true
	player.override_input = Vector2(1, 0)
	await steps(50)
	var run_b: float = tree.get("parameters/blend/blend_amount")
	player.override_input = Vector2.ZERO
	await steps(60)
	player.use_override = false
	var back_b: float = tree.get("parameters/blend/blend_amount")
	check("Idle/Run blend follows the speed", idle_b < 0.05 and run_b > 0.9 and back_b < 0.1,
		"idle=%.2f run=%.2f stopped=%.2f" % [idle_b, run_b, back_b])

	# sword skinned to the socket bone
	var sword := false
	for mi in hero.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) == "Sword" and (mi as MeshInstance3D).skin != null:
			sword = true
	var skel := hero.find_children("*", "Skeleton3D", true, false)
	var socket := skel.size() > 0 and (skel[0] as Skeleton3D).find_bone("WeaponSocket.R") >= 0
	check("sword is skinned to the rig (WeaponSocket.R)", sword and socket,
		"sword=%s socket=%s" % [sword, socket])

	# outline: thin, tied to the theme width / slider, off with OUTLINE OFF
	var body: StandardMaterial3D = hero.get("body_mat")
	# px for a 1920 px tall screen (the headless window is tiny)
	var k := 1920.0 / float(hero.get_viewport().size.y)
	var px: float = hero.call("outline_px") * k
	Looks.set_outline_width(0.06)
	var px2: float = hero.call("outline_px") * k
	Looks.set_outline_width(JunkTheme.get_default().outline_width)
	check("hero outline is thin and follows the outline width",
		body.next_pass != null and px > 0.8 and px < 3.0 and absf(px2 - px * 2.0) < 0.05,
		"px=%.2f at 0.03, %.2f at 0.06 (1920 px screen)" % [px, px2])

	# collision height
	var shape := (player.get_node("Shape") as CollisionShape3D)
	var cyl := shape.shape as CylinderShape3D
	var top := shape.position.y + cyl.height * 0.5
	check("collision matches HINGE's 1.73 m",
		absf(top - 1.73) < 0.03 and shape.position.y - cyl.height * 0.5 >= 0.04,
		"bottom=%.2f top=%.2f" % [shape.position.y - cyl.height * 0.5, top])


# free spots for the player's cylinder on a grid, plus a flood fill from spawn
func _free_grid(step: float) -> Dictionary:
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CylinderShape3D.new()
	s.radius = R
	s.height = 1.4
	q.shape = s
	q.exclude = [player.get_rid()]
	q.collide_with_bodies = true

	# probe every grid spot (barrels, walls and robots do not count)
	var hx := chapter.arena_size.x * 0.5 - R
	var hz := chapter.arena_size.y * 0.5 - R
	var free := {}
	var nx := int(hx * 2.0 / step)
	var nz := int(hz * 2.0 / step)
	for j in nz + 1:
		for i in nx + 1:
			var p := Vector3(-hx + i * step, 0.8, -hz + j * step)
			q.transform = Transform3D(Basis(), p)
			var hits := space.intersect_shape(q, 4)
			var blocked := false
			for h in hits:
				var c: Object = h["collider"]
				if (not (c is RigidBody3D) and not (c as Node).name == "Walls"
					and not (c as Node).is_in_group("enemy")):
					blocked = true
			free[Vector2i(i, j)] = not blocked
	return {"free": free, "nx": nx, "nz": nz, "hx": hx, "hz": hz}


func _test_open_layout() -> void:
	var g := _free_grid(0.5)
	var free: Dictionary = g["free"]
	var total := free.size()
	var n_free := 0
	for k in free:
		if free[k]:
			n_free += 1
	# central combat area (the middle 60 % of the yard) is almost all open
	var c_tot := 0
	var c_free := 0
	for k in free:
		var x := -float(g["hx"]) + (k as Vector2i).x * 0.5
		var z := -float(g["hz"]) + (k as Vector2i).y * 0.5
		if absf(x) < 8.0 and absf(z) < 9.5:
			c_tot += 1
			if free[k]:
				c_free += 1
	var open := float(n_free) / total
	var centre := float(c_free) / maxf(1.0, c_tot)
	# step 1 polish: two islands and a few clusters set in from the fences break up the middle, so
	# the centre is no longer empty; the yard stays at least 65 % open
	check("yard is mostly open ground (combat space)", open > 0.65 and centre > 0.82,
		"open=%.0f%% centre=%.0f%%" % [open * 100.0, centre * 100.0])

	# every free spot is reachable from spawn (no sealed pockets)
	var start := Vector2i(roundi((chapter.spawn.x + float(g["hx"])) / 0.5),
		roundi((chapter.spawn.z + float(g["hz"])) / 0.5))
	var seen := {start: true}
	var todo: Array[Vector2i] = [start]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Vector2i = c + d
			if free.get(nb, false) and not seen.has(nb):
				seen[nb] = true
				todo.append(nb)
	check("every open spot is reachable from spawn", seen.size() >= n_free - 2,
		"reached=%d free=%d" % [seen.size(), n_free])

	# no dead-end notches: a free spot with walls/props on 3 sides within 1 m is a pocket (a lane
	# 3 m wide between prop surfaces leaves 3 - 2 x 0.38 = 2.24 m for the player's centre)
	var pockets := 0
	var where := ""
	for k in free:
		if not free[k]:
			continue
		var blocked_dirs := 0
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			for r in range(1, 3):
				if not free.get((k as Vector2i) + d * r, false):
					blocked_dirs += 1
					break
		if blocked_dirs >= 3:
			pockets += 1
			if where.length() < 200:
				where += " (%.1f, %.1f)" % [-float(g["hx"]) + (k as Vector2i).x * 0.5,
					-float(g["hz"]) + (k as Vector2i).y * 0.5]
	check("no pockets narrower than 3 m to get wedged in", pockets == 0,
		"pockets=%d %s" % [pockets, where])
	_test_lanes()


# open spots away from the fences sit in lanes ~3 m wide (2 m of free centres = 2.76 m of gap)
func _test_lanes() -> void:
	var st := 0.25
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CylinderShape3D.new()
	s.radius = R
	s.height = 1.4
	q.shape = s
	q.exclude = [player.get_rid()]

	# free map of player centres, 25 cm grid
	var hx := chapter.arena_size.x * 0.5 - R
	var hz := chapter.arena_size.y * 0.5 - R
	var nx := int(hx * 2.0 / st) + 1
	var nz := int(hz * 2.0 / st) + 1
	var f := PackedByteArray()
	f.resize(nx * nz)
	for j in nz:
		for i in nx:
			q.transform = Transform3D(Basis(), Vector3(-hx + i * st, 0.8, -hz + j * st))
			var ok := 1
			for h in space.intersect_shape(q, 4):
				var c: Object = h["collider"]
				if (not (c is RigidBody3D) and (c as Node).name != "Walls"
					and not (c as Node).is_in_group("enemy")):
					ok = 0
			f[j * nx + i] = ok

	# narrow spots, ignoring the 1.6 m strip along the fences (the pocket test covers that)
	var bad := LaneCheck.narrow(f, nx, nz, 9)
	var inner := 0
	var where := ""
	for k in bad:
		var x := -hx + (k % nx) * st
		var z := -hz + (k / nx) * st
		if absf(x) < hx - 1.6 and absf(z) < hz - 1.6:
			inner += 1
			if where.length() < 160:
				where += " (%.2f, %.2f)" % [x, z]
	check("lanes between junk are at least about 3 m wide", inner == 0,
		"narrow spots=%d %s" % [inner, where])


func _test_shadows_stable() -> void:
	var sun := chapter.sun
	var d0 := sun.directional_shadow_max_distance
	player.teleport(Vector3(0, 0, -9))
	await steps(20)
	var d1 := sun.directional_shadow_max_distance
	player.teleport(chapter.spawn)
	await steps(5)

	# SHADOW SOFT slider
	var panel: DebugPanel = main.get("panel")
	var soft := panel.sliders["shadow_soft"] as FSlider
	var before := sun.shadow_blur
	soft.set_from_ratio(0.75)
	var live := sun.shadow_blur
	panel.set_outline(false)
	panel.set_outline(true)
	check("SHADOW SOFT slider sets the blur live (and survives OUTLINE ON/OFF)",
		absf(live - 4.5) < 0.06 and absf(sun.shadow_blur - 4.5) < 0.06
		and panel.copy_values_text().contains("shadow=4.5"),
		"theme=%.1f live=%.1f after toggle=%.1f" % [before, live, sun.shadow_blur])
	soft.set_from_ratio(before / 6.0)

	# SUN HEIGHT slider
	var th := JunkTheme.get_default()
	var sh := panel.sliders["sun_height"] as FSlider
	var el0 := th.sun_elevation
	var fwd := -sun.global_transform.basis.z
	var meas := rad_to_deg(asin(-fwd.y))
	sh.set_from_ratio((40.0 - 15.0) / 74.0)
	var fwd2 := -sun.global_transform.basis.z
	var meas2 := rad_to_deg(asin(-fwd2.y))
	sh.set_from_ratio((el0 - 15.0) / 74.0)
	check("sun is high (short shadows) and SUN HEIGHT moves it live",
		el0 >= 55.0 and absf(meas - el0) < 0.5 and absf(meas2 - 40.0) < 0.6
		and panel.copy_values_text().contains("sun=%d" % roundi(el0)),
		"theme=%.0f sun=%.1f slider40=%.1f" % [el0, meas, meas2])

	# theme shadow values + fixed range
	check("shadows are soft and light (theme values applied)",
		sun.shadow_opacity < 0.9 and absf(sun.shadow_opacity - th.shadow_opacity) < 0.001
		and sun.shadow_blur >= 2.0,
		"opacity=%.2f blur=%.1f" % [sun.shadow_opacity, sun.shadow_blur])
	check("shadows: fixed range, no distance fade (same darkness everywhere)",
		absf(d0 - d1) < 0.001 and sun.directional_shadow_fade_start >= 0.999 and d0 >= 35.0,
		"range=%.1f fade_start=%.2f" % [d0, sun.directional_shadow_fade_start])


# ---- step 2: the slash


func _si() -> SlashInput:
	return main.get("slash_input")


func _sl() -> Slasher:
	return main.get("slasher")


# fake finger down / up on the slash input
func _touch(pos: Vector2, pressed: bool, idx := 3) -> bool:
	var t := InputEventScreenTouch.new()
	t.index = idx
	t.position = pos
	t.pressed = pressed
	return _si().handle_event(t)


# fake finger move on the slash input
func _drag(pos: Vector2, idx := 3) -> bool:
	var d := InputEventScreenDrag.new()
	d.index = idx
	d.position = pos
	return _si().handle_event(d)


# stop any swing and juice, then a few calm frames
func _settle_slash() -> void:
	var sl := _sl()
	sl.cancel()
	sl.juice.reset()
	await steps(3)


func _test_loading_honest() -> void:
	var log: Array = main.get("load_log")
	var names := []
	var last := -1.0
	var mono := true
	var warm_steps := 0
	var in_warm := false

	# walk the log: step names, bar never goes back, warm-up batches
	for e in log:
		if e[0] == "s":
			names.append(e[1])
			in_warm = e[1] == "WARMING SHADERS"
		else:
			var v: float = e[1]
			if v < last - 0.0001:
				mono = false
			last = v
			if in_warm:
				warm_steps += 1

	var want := ["LAYING THE GROUND", "PILING THE JUNK", "WAKING THE DUMMY", "WARMING SHADERS"]
	var all_there := true
	for w in want:
		all_there = all_there and names.has(w)
	check("loading: the bar follows the real build steps (ground, props, dummy, shader warm-up)",
		all_there and mono and absf(last - 1.0) < 0.001 and warm_steps >= 3,
		"steps=%s monotonic=%s last=%.2f warm batches=%d" % [names, mono, last, warm_steps])


func _test_slash_settings() -> void:
	var st := load("res://settings/slash.tres") as SlashSettings
	var sl := _sl()
	check("slash settings load (ink = 0.75 x the ring's circumference, ring radius)",
		st != null and absf(st.stroke_turns - 0.75) < 0.001 and st.ring_radius > 1.5
		and absf(sl.max_len() - 0.75 * TAU * sl.settings.ring_radius) < 0.001
		and absf(sl.settings.max_rotation() - deg_to_rad(270.0)) < 0.001,
		"ink=%.2f m" % sl.max_len())

	# a slider for every value
	var panel: DebugPanel = main.get("panel")
	var missing := []
	for row in SlashSettings.SLIDERS:
		if not panel.slash_sliders.has(row[0]):
			missing.append(row[0])
	for k in ["swing_speed", "ring_radius", "dash_speed", "draw_slowmo", "hitstop_ms", "shake",
		"goo_amount", "recovery_full", "kill_slowmo", "step_back", "lunge", "crouch",
		"hop_threshold", "ik_stiffness", "follow_lag", "ring_alpha"]:
		if not panel.slash_sliders.has(k):
			missing.append(k)
	check("SLASH panel has a slider for every tuning value",
		missing.is_empty() and panel.mode_buttons.size() == 2 and panel.walker_btn != null,
		"missing=%s" % [missing])

	# sliders move live values
	var s := panel.slash_sliders["swing_speed"] as FSlider
	var before := sl.settings.swing_speed
	s.set_from_ratio(1.0)
	var live := sl.settings.swing_speed
	s.set_from_ratio((before - s.min_v) / (s.max_v - s.min_v))
	var txt := sl.settings.copy_text()
	check("slash sliders change the live values, COPY VALUES lists them",
		absf(live - 60.0) < 0.01 and absf(sl.settings.swing_speed - before) < 0.6
		and txt.begins_with("slash mode=A style=DRAW") and txt.contains("ring_radius=")
		and txt.contains("hitstop_ms=") and txt.contains("step_back=")
		and txt.contains("follow_lag=") and txt.contains("ring_alpha="), txt)


# SLASH + CAMERA panels: short BASIC list with hints, ADVANCED, defaults shown, RESET, tap-to-reset
func _test_panel_reset_and_hints() -> void:
	var sl := _sl()
	var panel: DebugPanel = main.get("panel")

	# BASIC list + hints
	var basic := []
	var no_hint := []
	for row in SlashSettings.SLIDERS:
		if row.size() < 8 or String(row[6]).length() < 12:
			no_hint.append(row[0])
		elif row[7]:
			basic.append(row[0])
	var want := ["swing_speed", "ring_radius", "recovery_full", "stun_time", "hit_impact", "goo_amount"]
	check("SLASH panel: a short BASIC list (speed, range, recovery, stun, impact, goo), every slider has a plain hint",
		basic == want and no_hint.is_empty(), "basic=%s no hint=%s" % [basic, no_hint])

	# ADVANCED
	var hidden: bool = (not panel.advanced_box.visible
		and not panel.slash_rows["step_back"].is_visible_in_tree()
		and panel.advanced_btn.text.begins_with("ADVANCED"))
	var was_open := panel.slash_panel.visible
	panel.set_slash_open(true)
	panel.advanced_btn.pressed.emit()
	var shown: bool = (panel.advanced_box.visible
		and panel.slash_rows["step_back"].is_visible_in_tree())
	panel.advanced_btn.pressed.emit()
	panel.set_slash_open(was_open)
	check("SLASH panel: ADVANCED hides the rest until tapped",
		hidden and shown and not panel.advanced_box.visible, "hidden=%s shown=%s" % [hidden, shown])

	# default labels
	var sv := panel.slash_values["swing_speed"] as Button
	check("SLASH panel: each value shows its default, e.g. '22.0 m/s (default 22.0)'",
		sv.text == "22.0 m/s (default 22.0)"
		and (panel.slash_values["hop_threshold"] as Button).text == "200 deg (default 200)"
		and (panel.slash_values["goo_amount"] as Button).text == "x1.00 (default x1.00)",
		"'%s' / '%s'" % [sv.text, (panel.slash_values["hop_threshold"] as Button).text])

	# move a few sliders, tap one value, then RESET
	(panel.slash_sliders["swing_speed"] as FSlider).set_from_ratio(1.0)
	(panel.slash_sliders["ring_radius"] as FSlider).set_from_ratio(0.0)
	(panel.slash_sliders["sparks"] as FSlider).set_from_ratio(1.0)
	var moved := (absf(sl.settings.swing_speed - 60.0) < 0.01 and sl.settings.ring_radius < 1.01
		and sv.text.begins_with("60.0 m/s"))
	(panel.slash_values["swing_speed"] as Button).pressed.emit()
	var one := absf(sl.settings.swing_speed - 22.0) < 0.001 and sl.settings.ring_radius < 1.01
	panel.slash_reset_btn.pressed.emit()
	var all := (absf(sl.settings.ring_radius - sl.defaults.ring_radius) < 0.001
		and absf(sl.settings.sparks - sl.defaults.sparks) < 0.001
		and absf(sl.settings.swing_speed - 22.0) < 0.001)
	var copy := sl.settings.copy_text()
	check("SLASH panel: tap a value = that slider back to default; RESET = all back; COPY VALUES still has every value",
		moved and one and all and copy.contains("hit_impact=1.00")
		and copy.contains("clang_height=0.45") and copy.contains("swing_ease=")
		and copy.contains("sparks="), "moved=%s one=%s all=%s" % [moved, one, all])

	# CAMERA panel
	var pitch0: float = panel.cam_defaults["pitch"]
	var fov0: float = panel.cam_defaults["fov"]
	(panel.sliders["pitch"] as FSlider).set_from_ratio(1.0)
	(panel.sliders["fov"] as FSlider).set_from_ratio(0.0)
	var cam_moved := absf(rig.settings.pitch - 90.0) < 0.01
	(panel.values["fov"] as Button).pressed.emit()
	var cam_one := absf(rig.settings.fov - fov0) < 0.01 and absf(rig.settings.pitch - 90.0) < 0.01
	panel.reset_btn.pressed.emit()
	var pv := panel.values["pitch"] as Button
	check("CAMERA panel: RESET and tap-a-value reset, values show their default",
		cam_moved and cam_one and absf(rig.settings.pitch - pitch0) < 0.01
		and pv.text == "%d deg (default %d)" % [roundi(pitch0), roundi(pitch0)],
		"pitch '%s' fov %.1f" % [pv.text, rig.settings.fov])


# screen point of a flat offset from HINGE (where the finger draws)
func _px(rel: Vector3) -> Vector2:
	var h := player.global_position
	return rig.cam.unproject_position(Vector3(h.x + rel.x, 0.0, h.z + rel.z))


# draw through flat offsets, one point per physics frame
# returns the max swing weight while the finger was down (must stay 0 in DRAW THEN RELEASE)
func _draw_line(pts: Array, lift := true) -> float:
	var sl := _sl()
	var sp := sl.pose()
	var max_w := 0.0
	_touch(_px(pts[0]), true)
	await steps(1)
	for i in range(1, pts.size()):
		_drag(_px(pts[i]))
		await steps(1)
		max_w = maxf(max_w, sp.w if sp != null else 0.0)
	if lift:
		_touch(_px(pts[pts.size() - 1]), false)
	return max_w


# n+1 points on an arc of radius r around HINGE
func _arc(r: float, a0: float, a1: float, n: int) -> Array:
	var out := []
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		out.append(Vector3(cos(a), 0, sin(a)) * r)
	return out


# n+1 points on a straight segment
func _seg(p0: Vector3, p1: Vector3, n: int) -> Array:
	var out := []
	for i in n + 1:
		out.append(p0.lerp(p1, float(i) / n))
	return out


# wait until the slasher is back to IDLE (or give up)
func _wait_idle(max_frames := 240) -> void:
	var sl := _sl()
	for i in max_frames:
		if sl.state == Slasher.IDLE:
			return
		await steps(1)


func _test_slash_mode_a() -> void:
	var sl := _sl()
	var stick: FloatStick = main.get("stick")
	await _settle_slash()
	sl.set_mode(0)
	sl.set_style(0)
	player.teleport(Vector3(-4.0, 0, 7.5))
	rig.snap()
	await steps(5)
	var r := sl.settings.ring_radius

	# a press on the stick goes to the stick, not to the blade
	var took := _touch(stick.base_center(), true, 5)
	check("STICK + DRAW: a touch on the stick never starts a swing", not took and sl.state == Slasher.IDLE)
	check("RING: subtle when idle (25-35% alpha), from the settings",
		sl.ring.alpha() >= 0.25 and sl.ring.alpha() <= 0.35
		and absf(sl.ring.alpha() - sl.settings.ring_alpha) < 0.001, "alpha=%.2f" % sl.ring.alpha())

	# 1. a ZIGZAG inside the ring is accepted, shown as a preview, and NOTHING swings before the lift
	var zig := [Vector3(-1.4, 0, -0.6), Vector3(-0.8, 0, -1.6), Vector3(-0.2, 0, -0.5),
		Vector3(0.4, 0, -1.7), Vector3(1.0, 0, -0.6), Vector3(1.5, 0, -1.5)]
	var pts := []
	for i in zig.size() - 1:
		pts.append_array(_seg(zig[i], zig[i + 1], 4).slice(0 if i == 0 else 1))
	var want_len := 0.0
	for i in zig.size() - 1:
		want_len += (zig[i] as Vector3).distance_to(zig[i + 1])
	var swings0 := sl.swings
	var cuts0 := sl.cuts
	var max_w := await _draw_line(pts, false)
	await steps(20)   # the finger rests: still no swing
	var bright := sl.ring.alpha()
	check("DRAW THEN RELEASE: a zigzag inside the ring is accepted (preview line, ink used)",
		sl.state == Slasher.DRAW and sl.stroke.size() > 10
		and absf(sl.stroke.length - want_len) < 0.15 and sl.stroke.clamped == 0 and sl.line.visible
		and sl.line.shown_pts == sl.stroke.size(),
		"state=%d pts=%d len=%.2f want=%.2f" % [
			sl.state, sl.stroke.size(), sl.stroke.length, want_len])
	check("DRAW THEN RELEASE: no swing before the finger lifts",
		max_w < 0.01 and sl.swings == swings0 and sl.trail.samples.size() == 0 and sl.cuts == cuts0
		and float(player.get_node("ModelPivot").get("model").get("swing_w")) < 0.01,
		"max w=%.3f swings=%d" % [max_w, sl.swings - swings0])
	check("RING: a bit brighter while drawing", bright > sl.settings.ring_alpha + 0.05,
		"drawing alpha=%.2f" % bright)

	# lift
	_touch(_px(zig[zig.size() - 1]), false)
	await steps(1)
	check("DRAW THEN RELEASE: lifting the finger starts the swing along the line",
		sl.state == Slasher.SWING and sl.swings == swings0 + 1, "state=%d" % sl.state)
	var short_rec := 0.0
	for i in 120:
		await steps(1)
		if sl.state == Slasher.RECOVER:
			short_rec = sl.recover_total
			break
	check("the swing ends with a recovery scaled by the line length",
		short_rec >= sl.settings.recovery_min - 0.001 and short_rec < sl.settings.recovery_full,
		"recovery=%.2f s for %.2f m clang=%s at %s hero=%s" % [short_rec, sl.stroke.length,
		(sl.last_clang.get("prop") as Node).name if sl.last_clang.get("prop") != null else "-",
		sl.last_clang.get("at"), player.global_position])

	# no new swing during the recovery
	_touch(_px(Vector3(0.5, 0, -1.0)), true)
	_drag(_px(Vector3(-0.5, 0, -1.0)))
	await steps(1)
	check("anti-spam: no new stroke during the recovery", sl.state == Slasher.RECOVER,
		"state=%d" % sl.state)
	_touch(_px(Vector3(-0.5, 0, -1.0)), false)
	await _wait_idle()

	# 2. with DASH RETURN off, a stroke that STARTS outside the ring does nothing
	swings0 = sl.swings
	var dash_was := sl.settings.dash_return
	sl.settings.dash_return = false
	await _draw_line(_seg(Vector3(r + 0.8, 0, 0), Vector3(0.5, 0, -0.5), 8))
	await steps(3)
	sl.settings.dash_return = dash_was
	check("dash return off: a stroke that starts outside the ring is ignored",
		sl.state == Slasher.IDLE and sl.swings == swings0 and sl.stroke.is_empty(),
		"state=%d swings=%d" % [sl.state, sl.swings - swings0])

	# the part of a line outside the ring is pulled onto its edge
	await _draw_line(_seg(Vector3(0.8, 0, -0.4), Vector3(r + 1.5, 0, -0.4), 10), false)
	var inside := true
	for p in sl.stroke.pts:
		inside = inside and p.length() <= r + 0.001
	check("the part of a line outside the ring is clamped to its edge",
		sl.state == Slasher.DRAW and inside and sl.stroke.clamped > 0,
		"clamped=%d" % sl.stroke.clamped)
	_touch(Vector2.ZERO, false)
	await _wait_idle()

	# 3. INK: a long back-and-forth line stops at 0.75 x the circumference, no swing until the lift
	var long := []
	for k in 14:
		if k % 2 == 0:
			long.append_array(_seg(
				Vector3(-1.8, 0, -0.3 - 0.1 * k), Vector3(1.8, 0, -0.35 - 0.1 * k), 6))
		else:
			long.append_array(_seg(
				Vector3(1.8, 0, -0.35 - 0.1 * k), Vector3(-1.8, 0, -0.3 - 0.1 * k), 6))
	swings0 = sl.swings
	await _draw_line(long, false)
	await steps(10)
	check("INK: the line stops growing at 0.75 x the ring's circumference (no swing yet)",
		sl.state == Slasher.DRAW and sl.stroke.full and absf(sl.stroke.length - sl.max_len()) < 0.01
		and sl.swings == swings0,
		"len=%.2f max=%.2f state=%d" % [sl.stroke.length, sl.max_len(), sl.state])

	# lift: full-ink swing
	_touch(Vector2.ZERO, false)
	await steps(1)
	var full_ok := sl.state == Slasher.SWING
	for i in 200:
		await steps(1)
		if sl.state == Slasher.RECOVER:
			break
	check("a full-ink swing runs on release and gets the full recovery (0.35 - 0.5 s)",
		full_ok and absf(sl.recover_total - sl.settings.recovery_full) < 0.01
		and sl.recover_total >= 0.35 and sl.recover_total <= 0.5,
		"recovery=%.2f s" % sl.recover_total)
	await _wait_idle()
	check("INK refills at once for the next stroke",
		sl.state == Slasher.IDLE and sl.stroke.is_empty())

	# 4. ROTATION: a tight spiral can never wind past 270 degrees around HINGE
	var st := SwingStroke.new()
	st.begin(Vector3(0.9, 0, 0), r, sl.max_len(), sl.settings.max_rotation())
	for i in 200:
		var a := float(i + 1) * 0.15
		st.add(Vector3(cos(a), 0, sin(a)) * 0.9)
	check("ROTATION: a spiral stops at 270 degrees of winding (no multi-turn spins)",
		st.full and st.out_of_turn and st.sweep() <= sl.settings.max_rotation() + 0.01
		and st.length < sl.max_len(),
		"sweep=%.0f deg len=%.2f" % [rad_to_deg(st.sweep()), st.length])

	# zigzags back and forth are fine
	var zz := SwingStroke.new()
	zz.begin(Vector3(1.5, 0, 0), r, 100.0, sl.settings.max_rotation())
	for k in 8:
		for i in 10:
			var a := (float(i) / 10.0 if k % 2 == 0 else 1.0 - float(i) / 10.0) * PI * 1.2
			zz.add(Vector3(cos(a), 0, sin(a)) * 1.5)
	check("ROTATION: back-and-forth zigzags around him are fine (only the range counts)",
		not zz.out_of_turn and zz.length > 20.0, "sweep=%.0f deg" % rad_to_deg(zz.sweep()))
	await _settle_slash()


# blade tip traces the drawn line (near, mid, far), steps back / lunges, planted feet never slide
func _test_tip_trace() -> void:
	var sl := _sl()
	var sp := sl.pose()
	check("HINGE has the full-body swing solve", sp != null and sp.ok)
	if sp == null:
		return
	await _settle_slash()
	sl.set_mode(0)
	sl.set_style(0)

	# the four test lines
	var r := sl.settings.ring_radius
	var cases := [
		["near", _seg(Vector3(-1.1, 0, -0.45), Vector3(1.1, 0, -0.45), 12)],
		["mid", _arc(1.5, deg_to_rad(-160.0), deg_to_rad(-30.0), 14)],
		["far", _arc(r * 0.88, deg_to_rad(-60.0), deg_to_rad(-140.0), 14)],
		["edge", _arc(r * 0.98, deg_to_rad(-60.0), deg_to_rad(-140.0), 14)],
		["zigzag", [Vector3(-1.6, 0, -1.0), Vector3(-0.6, 0, -2.0), Vector3(0.2, 0, -0.9),
			Vector3(1.2, 0, -1.9)]],
	]
	for c in cases:
		var name: String = c[0]
		var raw: Array = c[1]
		var pts := []
		if name == "zigzag":
			for i in raw.size() - 1:
				pts.append_array(_seg(raw[i], raw[i + 1], 5).slice(0 if i == 0 else 1))
		else:
			pts = raw

		# draw it, then lift
		player.teleport(Vector3(-4.0, 0, 7.5))
		player.facing = 0.0
		rig.snap()
		await steps(40)
		await _draw_line(pts, false)
		sp.reset_metrics()
		_touch(Vector2.ZERO, false)
		var worst := 0.0
		var worst_line := 0.0
		var frames := 0
		var cam := rig.cam
		var h0 := player.global_position
		var px_m := cam.unproject_position(h0).distance_to(cam.unproject_position(h0 + Vector3(1, 0, 0)))

		var back := 0.0
		var fwd := 0.0
		var pull := 0.0
		var bend := 9.0
		var lean_back := 0.0
		var closest := sl.stroke.closest()
		var cdir := Vector3(closest.x, 0, closest.z).normalized()
		var stroke := sl.stroke

		# watch the swing: tip error, tip vs line on screen, body offset
		for i in 200:
			await steps(1)
			if sl.state == Slasher.SWING and sl.phase == Slasher.PATH and sp.w > 0.99:
				frames += 1
				worst = maxf(worst, sp.tip_error)
				# ON SCREEN: the posed tip against the drawn line as the player sees it
				var tp := cam.unproject_position(sp.last_tip)
				var best := 1e9
				for k in pts.size() - 1:
					var a := cam.unproject_position(h0 + (pts[k] as Vector3))
					var b := cam.unproject_position(h0 + (pts[k + 1] as Vector3))
					best = minf(best, Geometry2D.get_closest_point_to_segment(tp, a, b).distance_to(tp))
				worst_line = maxf(worst_line, best / px_m)
				if OS.has_environment("TIPDBG"):
					print("DBG %s s=%.2f rel=%s err=%.3f off=%s tgt_y=%.2f tip_y=%.2f" % [
						name, sl.swing_s, sl.tip_rel, sp.tip_error, sp.root_off, sp.tip_target.y,
						sp.last_tip.y])
			var off := sp.root_off * sp.w
			back = minf(back, off.dot(cdir))

			# close cut stuff: arm pulled in, elbow bent, waist leaning back
			if sl.state == Slasher.SWING and sl.phase == Slasher.PATH:
				pull = maxf(pull, sp.arm_pull)
				bend = minf(bend, sp.elbow_bend)
				lean_back = maxf(lean_back, -sp.lean)
			var tip_dir := Vector3(sl.tip_rel.x, 0, sl.tip_rel.z).normalized()
			fwd = maxf(fwd, off.dot(tip_dir))
			if sl.state != Slasher.SWING:
				break

		check("TIP TRACE (%s): the KAGE tip follows the drawn line ON SCREEN within 15 cm (and its 3D target within 15 cm)" % name,
			frames >= 3 and worst < 0.15 and worst_line < 0.15,
			"frames=%d max tip-target=%.3f m max tip-line on screen=%.3f m" % [
				frames, worst, worst_line])
		if name == "near":
			check("CLOSE CUT: feet stay planted, no stepping back", sp.steps_taken == 0 and back > -0.1,
				"steps %d, body moved back %.2f m" % [sp.steps_taken, -back])
			check("CLOSE CUT: he pulls the sword arm in (elbow bent) and leans back from the waist",
				pull > 0.8 and bend < 0.85 and lean_back > deg_to_rad(6.0),
				"pull-in %.2f, hand at %.0f %% of the arm, lean back %.0f deg" % [
					pull, bend * 100.0, rad_to_deg(lean_back)])
		if name == "edge":
			check("LUNGE (ring edge): a long ninja step reaches it (front foot lunges, back foot slides up), no walking",
				sp.walk_steps == 0 and sp.lunge_steps >= 1,
				"stride %.2f m, lunges %d, back foot slides %d, walk steps %d" % [
					sp.max_stride_seen, sp.lunge_steps, sp.slide_steps, sp.walk_steps])
		if name == "far":
			# (the raised tip sits toward the camera, a little closer)
			check("BODY: a line out near the ring makes him lunge forward", fwd > 0.2,
				"lunge %.2f m" % fwd)
			check("LUNGE: one foot stays planted, the other takes a long stride (no walking)",
				sp.max_stride_seen > 0.55 and sp.walk_steps == 0 and sp.lunge_steps >= 1,
				"stride %.2f m, lunges %d, walk steps %d" % [
					sp.max_stride_seen, sp.lunge_steps, sp.walk_steps])
		check("FEET (%s): planted feet do not slide (< 3 cm), he steps instead" % name,
			sp.foot_slide < 0.03, "max slide=%.3f m steps=%d" % [sp.foot_slide, sp.steps_taken])
		await _wait_idle()
		for i in 40:
			await steps(1)
	check("BODY: the step / lunge settles back after the swing",
		sp.root_off.length() < 0.05 and sp.w < 0.05,
		"offset=%.3f w=%.2f" % [sp.root_off.length(), sp.w])
	await _settle_slash()


# step 2f: 3d blade (high, dip, rise), wind-up, two hands on wide cuts, wrist roll, all on sliders
func _test_swing_style() -> void:
	var sl := _sl()
	var sp := sl.pose()
	var panel: DebugPanel = main.get("panel")

	# sliders
	var missing := []
	for k in ["max_stride", "lunge_depth", "blade_arc", "windup", "follow_through", "blade_snap",
		"wrist_roll", "two_hand", "screen_lock", "arm_pull_in", "waist_lean_back"]:
		if not panel.slash_sliders.has(k) or not sl.settings.copy_text().contains(k + "="):
			missing.append(k)
	check("SWING STYLE sliders (ADVANCED) with plain hints, in COPY VALUES and RESET",
		missing.is_empty() and panel.slash_rows["blade_arc"].get_parent() != null
		and absf(sl.defaults.blade_arc - 0.6) < 0.001 and sl.defaults.step_back == 0.0,
		"missing=%s" % [missing])

	# a wide sweep
	await _settle_slash()
	sl.set_mode(0)
	sl.set_style(0)
	player.teleport(Vector3(-4.0, 0, 7.5))
	player.facing = 0.0
	rig.snap()
	await steps(40)
	var pts := _arc(1.6, deg_to_rad(-170.0), deg_to_rad(-20.0), 16)   # a wide sweep (150 degrees)
	await _draw_line(pts, false)

	# regression (editor crash): the swing starts while a foot is mid-step from the old stepping,
	# so it has no lunge target yet
	var f1: Dictionary = sp.feet[1]
	f1["planted"] = true
	f1["plant"] = Vector3(player.global_position.x + 0.1, 0.0, player.global_position.z)
	f1["from"] = f1["plant"]
	f1["t"] = 0.4
	f1.erase("to")

	# lift and record heights, grip, roll and trail through the swing
	var runs0 := sp.runs
	_touch(Vector2.ZERO, false)
	var gy := player.global_position.y
	var wind_max := 0.0
	var start_h := -1.0
	var heights := []
	var grip_mid := 0.0
	var roll_end := 0.0
	var grip_end := 1.0
	var trail_ys := []
	for i in 200:
		await steps(1)
		if sl.state != Slasher.SWING:
			break
		var ty := sp.tip_target.y - gy
		if sl.phase == Slasher.WIND:
			wind_max = maxf(wind_max, ty)
		elif sl.phase == Slasher.PATH and sp.w > 0.99:
			if start_h < 0.0:
				start_h = ty
			heights.append([sl.swing_s / maxf(sl.stroke.length, 0.01), sp.last_tip.y - gy])
			grip_mid = maxf(grip_mid, sp.grip)
			for tv in sl.trail.tips:
				trail_ys.append(tv.y)
		elif sl.phase == Slasher.OVER:
			roll_end = maxf(roll_end, sp.roll)
			grip_end = minf(grip_end, sp.grip_target)

	# lowest point, first and last height, trail range
	var lo := 9.0
	var lo_u := 0.0
	var first := -1.0
	var last := -1.0
	for hh in heights:
		if hh[1] < lo:
			lo = hh[1]
			lo_u = hh[0]
	if heights.size() > 2:
		first = heights[0][1]
		last = heights[heights.size() - 1][1]
	var tmin := 9.0
	var tmax := -9.0
	for y in trail_ys:
		tmin = minf(tmin, y)
		tmax = maxf(tmax, y)

	check("3D BLADE ARC: the tip starts high, dips through the middle of the cut and rises at the end",
		heights.size() > 4 and first - lo > 0.25 and last - lo > 0.1 and lo_u > 0.2 and lo_u < 0.85,
		"start %.2f m, low %.2f m at %.0f %%, end %.2f m" % [first, lo, lo_u * 100.0, last])
	check("3D BLADE ARC: the cobalt trail (the real blade) shows the height change",
		tmax - tmin > 0.25, "trail heights %.2f .. %.2f m" % [tmin, tmax])
	check("WIND-UP: the blade coils up above the start of the line before the cut",
		wind_max > start_h + 0.15,
		"wind-up peak %.2f m, cut starts at %.2f m" % [wind_max, start_h])
	check("no crash when a swing starts while a foot is mid-step (the lunge reads a missing target safely)",
		sp.runs > runs0 + 5 and heights.size() > 4, "solve runs %d" % (sp.runs - runs0))
	check("TWO HANDS on a wide cut, released for the follow-through; the wrist rolls the blade over",
		grip_mid > 0.6 and grip_end < 0.01 and roll_end > deg_to_rad(40.0),
		"grip %.2f, grip at the end %.2f, roll %.0f deg" % [
			grip_mid, grip_end, rad_to_deg(roll_end)])
	await _wait_idle()
	await _settle_slash()

	# BLADE ARC 0 = flat (the old look) still works
	var arc0 := sl.settings.blade_arc
	sl.settings.blade_arc = 0.0
	await _draw_line(pts, false)
	_touch(Vector2.ZERO, false)
	var hmin := 9.0
	var hmax := 0.0
	for i in 200:
		await steps(1)
		if sl.state != Slasher.SWING:
			break
		if sl.phase == Slasher.PATH and sp.w > 0.99:
			hmin = minf(hmin, sp.tip_target.y - gy)
			hmax = maxf(hmax, sp.tip_target.y - gy)
	sl.settings.blade_arc = arc0
	check("BLADE ARC 0 keeps the blade at one height (the old flat sweep)", hmax - hmin < 0.08,
		"height %.2f .. %.2f m" % [hmin, hmax])
	await _wait_idle()
	await _settle_slash()

	# STROKE FOLLOW: a line pushed out past a plain sweep lifts the blade through the middle
	var sweep_pts := _arc(1.5, deg_to_rad(-150.0), deg_to_rad(-30.0), 14)
	var push_pts := []
	for i in 15:
		var u := float(i) / 14.0
		var ang := lerpf(deg_to_rad(-150.0), deg_to_rad(-30.0), u)
		push_pts.append(Vector3(cos(ang), 0, sin(ang)) * (1.5 + 0.9 * sin(PI * u)))
	var mids := []
	for line_pts in [sweep_pts, push_pts]:
		await _draw_line(line_pts, false)
		_touch(Vector2.ZERO, false)
		var hs := []
		for i in 200:
			await steps(1)
			if sl.state != Slasher.SWING:
				break
			if sl.phase == Slasher.PATH and sp.w > 0.99:
				hs.append(sp.tip_target.y - gy)
		var mid := 0.0
		for j in range(hs.size() / 3, hs.size() * 2 / 3 + 1):
			if j < hs.size():
				mid = maxf(mid, hs[j])
		mids.append(mid)
		await _wait_idle()
		await _settle_slash()
	check("STROKE FOLLOW: a line pushed out mid cut lifts the blade through the middle, a plain sweep stays lower",
		mids[1] > mids[0] + 0.12, "plain sweep mid %.2f m, pushed out mid %.2f m" % [mids[0], mids[1]])


# LIVE style: the blade follows the finger in real time before the lift, then back to default
func _test_live_style() -> void:
	var sl := _sl()
	var panel: DebugPanel = main.get("panel")
	await _settle_slash()
	panel.set_style(1)
	player.teleport(Vector3(-4.0, 0, 7.5))
	rig.snap()
	await steps(20)
	var sp := sl.pose()
	var pts := _arc(1.6, deg_to_rad(-160.0), deg_to_rad(-20.0), 16)
	var max_w := await _draw_line(pts, false)
	await steps(6)
	check("LIVE: the blade follows the finger while it moves (swings before the lift)",
		sl.state == Slasher.SWING and sl.live and max_w > 0.5 and sl.trail.samples.size() > 2,
		"state=%d w=%.2f trail=%d" % [sl.state, max_w, sl.trail.samples.size()])

	# tip under the finger, on screen
	var last: Vector3 = pts[pts.size() - 1]
	var h := player.global_position
	var cam := rig.cam
	var px_m := cam.unproject_position(h).distance_to(cam.unproject_position(h + Vector3(1, 0, 0)))
	var gap := cam.unproject_position(sp.last_tip).distance_to(cam.unproject_position(h + last)) / px_m
	check("LIVE: the tip sits under the finger (on screen)", gap < 0.2, "gap=%.3f m" % gap)

	# lift
	_touch(Vector2.ZERO, false)
	for i in 30:
		await steps(1)
	check("LIVE: lifting ends the swing (recovery)",
		sl.state == Slasher.RECOVER or sl.state == Slasher.IDLE, "state=%d" % sl.state)

	# back to the default
	panel.set_style(0)
	check("default draw style is DRAW THEN RELEASE", sl.settings.draw_style == 0
		and (load("res://settings/slash.tres") as SlashSettings).draw_style == 0)
	await _settle_slash()
	await _wait_idle()


# waist twist, head look and cloth lag on top of the animation, then settle back
func _test_swing_pose() -> void:
	var sl := _sl()
	var pivot := player.get_node("ModelPivot") as PlayerVisual
	var hero := pivot.model
	var sp: SwingPose = hero.get("swing_pose")
	check("HINGE has the procedural swing modifier", sp != null and sp.ok, "pose=%s" % sp)
	if sp == null:
		return
	var sk := sp.get_skeleton()
	var hood := sk.find_bone("HoodTip")

	# a long arc, then watch the pose for 40 frames
	player.teleport(Vector3(-4.0, 0, 7.5))
	player.facing = 0.0
	await steps(30)
	var runs0 := sp.runs
	var facing0 := player.facing
	await _draw_line(_arc(1.6, deg_to_rad(-200.0), deg_to_rad(-20.0), 16), false)
	_touch(Vector2.ZERO, false)
	var max_twist := 0.0
	var max_cloth := 0.0
	var max_w := 0.0
	var max_look := 0.0
	for i in 40:
		await get_tree().process_frame
		await steps(1)
		max_twist = maxf(max_twist, absf(rad_to_deg(sp.last_twist)))
		max_cloth = maxf(max_cloth, absf(sp.cloth))
		max_w = maxf(max_w, sp.w)
		max_look = maxf(max_look, absf(sp.last_look))
	check("FULL-BODY SWING: the pose changes on top of the animation (waist twists, head looks, cloth lags)",
		sp.runs > runs0 and max_w > 0.9 and max_twist > 8.0 and max_cloth > 0.01 and max_look > 0.05
		and hood >= 0,
		"runs=%d w=%.2f twist=%.1f deg cloth=%.3f look=%.2f" % [
			sp.runs - runs0, max_w, max_twist, max_cloth, max_look])

	# settle
	for i in 60:
		await steps(1)
	check("FULL-BODY SWING: it settles back to the animation after the swing", sp.w < 0.05,
		"w=%.2f" % sp.w)
	check("FULL-BODY SWING: he keeps facing where the cut ended (no snap back)",
		absf(wrapf(player.facing - facing0, -PI, PI)) > 0.2
		and absf(wrapf(pivot.rotation.y - player.facing, -PI, PI)) < 0.01,
		"facing %.2f -> %.2f" % [facing0, player.facing])
	await _settle_slash()


# impact strength follows blade speed at contact, plus the render QUALITY levels
func _test_impact_and_quality() -> void:
	var sl := _sl()
	check("IMPACT: a faster blade hits harder (hit-stop, shake, goo, fling scale with it)",
		sl.impact_for(4.0) < sl.impact_for(14.0) and sl.impact_for(14.0) < sl.impact_for(30.0)
		and absf(sl.impact_for(sl.settings.impact_ref_speed) - 1.0) < 0.001,
		"4 m/s=%.2f 14=%.2f 30=%.2f" % [
			sl.impact_for(4.0), sl.impact_for(14.0), sl.impact_for(30.0)])

	# QUALITY tiers
	var q: Quality = main.get("quality")
	check("QUALITY node exists and starts on AUTO", q != null and Quality.auto,
		"label=%s" % Quality.label())
	if q == null:
		return
	q.choose(Quality.LOW)
	var vp := get_viewport()
	var low_ok := (Quality.settings().max_dpr[0] <= 1.0 and Quality.max_debris <= 8
		and Quality.max_splats <= 14 and Quality.goo_scale < 0.9
		and vp.msaa_3d == Viewport.MSAA_DISABLED)
	q.choose(Quality.HIGH)
	var high_ok := Quality.max_debris > 8 and Quality.goo_scale >= 1.0
	q.choose(Quality.MED, true)
	check("QUALITY LOW / MED / HIGH change canvas resolution, MSAA, shadows, goo and debris caps",
		low_ok and high_ok and Quality.auto and Quality.tier == Quality.MED,
		"now %s x%.2f" % [Quality.label(), Quality.scale])

	# static batching
	var chunks := chapter.find_children("Batch_*", "MeshInstance3D", false, false)
	var chunk_ok := not chunks.is_empty()
	for c in chunks:
		chunk_ok = (chunk_ok and (c as MeshInstance3D).material_override == Looks.solid()
			and (c as MeshInstance3D).mesh.get_surface_count() == 1)
	check("DRAW CALLS: solid props are merged into a few chunks (same shared material, originals hidden)",
		int(main.get("batched")) > 30 and chunk_ok and chunks.size() < 20,
		"props merged=%d chunks=%d" % [int(main.get("batched")), chunks.size()])

	# panel buttons
	var panel: DebugPanel = main.get("panel")
	check("SLASH panel has QUALITY (AUTO / LOW / MED / HIGH) and DRAW / LIVE buttons",
		panel.quality_buttons.size() == 4 and panel.style_buttons.size() == 2
		and sl.settings.copy_text().contains("quality="))


# cut single parts off the dummy: arm, antenna, tail
func _test_part_detach() -> void:
	var sp: DummySpawner = main.get("spawner")
	var d := sp.dummy
	check("a CYBORG DUMMY stands in the yard", d != null and d.alive and d.attached_count() == 6,
		"dummy=%s" % d)
	if d == null:
		return
	var sl := _sl()
	var bursts0 := sl.goo.bursts

	# a cut through the right arm only (the hit circle sits out past the body)
	var c: Array = d.hit_circle("arm_r")
	var cc: Vector2 = c[0]
	var hits := d.parts_hit_by_capsule(cc + Vector2(0, -0.5), cc + Vector2(0, 0.5), 0.05)
	var res := d.apply_cut(hits, Vector3.RIGHT)
	await steps(2)
	var deb := sp.debris.get_node_or_null("Debris_arm_r") as RigidBody3D
	check("cutting the arm detaches it (dummy stays up)",
		res == "part" and d.alive and not d.parts["arm_r"]["attached"] and d.attached_count() == 5,
		"res=%s hits=%s" % [res, hits])

	# it flies, goo splats
	var y0 := deb.global_position.y if deb != null else 0.0
	await steps(20)
	var flew := deb != null and is_instance_valid(deb) and (deb.linear_velocity.length() > 0.1
		or absf(deb.global_position.y - y0) > 0.05)
	check("the cut part flies off with physics", flew, "debris=%s" % deb)
	await steps(40)
	check("glowing goo bursts and splats on the ground",
		sl.goo.bursts > bursts0 and sl.goo.splats.size() > 0,
		"bursts=%d splats=%d" % [sl.goo.bursts - bursts0, sl.goo.splats.size()])

	# the antenna and the tail come off on their own too
	for part in ["antenna", "tail"]:
		var hc: Array = d.hit_circle(part)
		var at: Vector2 = hc[0]
		var away := (at - Vector2(d.global_position.x, d.global_position.z)).normalized()
		var tip := at + away * 0.3
		var h2 := d.parts_hit_by_capsule(tip, tip + away * 0.2, 0.12)
		d.apply_cut(h2, Vector3(away.x, 0, away.y))
	check("antenna and tail are detachable on their own",
		not d.parts["antenna"]["attached"] and not d.parts["tail"]["attached"] and d.alive,
		"attached=%d" % d.attached_count())


# a real stroke kills the dummy, juice fires, it respawns
func _test_kill_and_respawn() -> void:
	var sp: DummySpawner = main.get("spawner")
	var sl := _sl()
	await _settle_slash()
	var d := sp.dummy
	if d == null:
		check("dummy present for the kill test", false)
		return
	var kills0 := sl.kills
	var stops0 := sl.juice.hitstops
	var respawns0 := sp.respawns

	# a real stroke through the body (STICK + DRAW), like the ?demo=slash screenshot
	player.teleport(d.global_position + Vector3(0.0, 0, 1.6))
	rig.snap()
	await steps(5)
	var cam := rig.cam
	var a := cam.unproject_position(d.global_position + Vector3(1.6, 0, 0.3))
	var b := cam.unproject_position(d.global_position + Vector3(-1.6, 0, 0.0))
	_touch(a, true)
	var min_scale := 1.0
	var shook := false
	for i in 12:
		_drag(a.lerp(b, float(i + 1) / 12.0))
		await steps(1)
	_touch(b, false)   # DRAW THEN RELEASE: the swing (and the cut) comes on the lift

	# watch time scale + shake until the kill, then 3 more frames
	for i in 60:
		await steps(1)
		min_scale = minf(min_scale, Engine.time_scale)
		shook = shook or rig.shake_offset.length() > 0.001
		if sl.kills > kills0:
			for k in 3:
				await get_tree().process_frame
				min_scale = minf(min_scale, Engine.time_scale)
				shook = shook or rig.shake_offset.length() > 0.001
			break

	check("a stroke through the body kills the dummy (parts fly)",
		sl.kills > kills0 and (not is_instance_valid(d) or not d.alive),
		"kills=%d" % (sl.kills - kills0))
	check("JUICE: hit-stop, camera shake and kill slow-mo fire",
		sl.juice.hitstops > stops0 and shook and min_scale < 0.95,
		"hitstops=%d shake=%s min time scale=%.2f" % [sl.juice.hitstops - stops0, shook, min_scale])
	check("IMPACT: the hit's strength came from the blade speed at contact",
		sl.last_hit_speed > 1.0 and absf(sl.last_impact - sl.impact_for(sl.last_hit_speed)) < 0.001,
		"speed=%.1f m/s impact=%.2f" % [sl.last_hit_speed, sl.last_impact])

	# respawn 1.5 s (game time) after it is destroyed
	var t := 0.0
	sl.juice.reset()
	while sp.respawns == respawns0 and t < 4.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	var nd := sp.dummy
	check("the dummy respawns 1.5 s after it is destroyed, whole again",
		sp.respawns > respawns0 and t > 1.2 and t < 2.2 and nd != null and nd.alive
		and nd.attached_count() == 6, "after %.2f s" % t)
	await _settle_slash()


# ONE FINGER mode: no stick, he dashes along the line
func _test_slash_mode_b() -> void:
	var sl := _sl()
	var panel: DebugPanel = main.get("panel")
	var stick: FloatStick = main.get("stick")
	await _settle_slash()
	panel.set_mode(1)
	check("ONE FINGER: the stick is off", sl.mode_b() and not stick.enabled and not stick.visible)
	check("ONE FINGER: DRAW THEN RELEASE is the default style here too",
		sl.settings.draw_style == 0)

	# dash while the line is drawn
	panel.set_style(1)   # LIVE first: he dashes while the line is drawn
	player.teleport(Vector3(-9.5, 0, 9.0))   # a clear 12 m run to the east
	rig.snap()
	await steps(5)
	var vp := stick.size
	var p0 := Vector2(vp.x * 0.2, vp.y * 0.8)   # anywhere, even where the stick used to be
	var took := _touch(p0, true)
	check("ONE FINGER: slow-mo while the finger is down",
		took and absf(Engine.time_scale - sl.settings.draw_slowmo) < 0.01,
		"time scale=%.2f" % Engine.time_scale)
	var x0 := player.global_position.x
	for i in 10:
		_drag(p0 + Vector2(30.0 * (i + 1), 0))
		await steps(2)
	var x_live := player.global_position.x
	check("ONE FINGER: HINGE dashes along the line while it is drawn",
		sl.state == Slasher.DASH and x_live > x0 + 0.4,
		"dx=%.2f state=%d" % [x_live - x0, sl.state])

	# drawing far past the limit: the line stops at 270 degrees of the ring's length
	for i in 30:
		_drag(p0 + Vector2(300.0 + 40.0 * i, 0.0))
		await steps(1)
	check("ONE FINGER: the dash line obeys the same 270 degree length",
		sl.path_len <= sl.max_len() + 0.01 and sl.path_len > sl.max_len() * 0.9
		and absf(Engine.time_scale - 1.0) < 0.01,
		"line=%.2f max=%.2f time scale=%.2f" % [sl.path_len, sl.max_len(), Engine.time_scale])

	# lift, let the dash run out
	_touch(p0, false)
	var t := 0
	while sl.state == Slasher.DASH and t < 200:
		await steps(1)
		t += 1
	var end := sl.path[sl.path.size() - 1]
	var dist := Vector2(player.global_position.x - end.x, player.global_position.z - end.z).length()
	check("ONE FINGER: the dash finishes, then the same recovery", sl.state == Slasher.RECOVER
		and absf(sl.recover_total - sl.settings.recovery_for(sl.path_len)) < 0.01 and dist < 1.0,
		"state=%d end gap=%.2f recovery=%.2f" % [sl.state, dist, sl.recover_total])
	for i in 60:
		await steps(1)

	# DRAW THEN RELEASE (the default): the line is a preview, the dash starts on the lift
	panel.set_style(0)
	player.teleport(Vector3(-9.5, 0, 9.0))
	rig.snap()
	await steps(30)
	var hx0 := player.global_position.x
	var swings0 := sl.swings
	_touch(p0, true)
	var slow := absf(Engine.time_scale - sl.settings.draw_slowmo) < 0.01
	for i in 10:
		_drag(p0 + Vector2(30.0 * (i + 1), 0))
		await steps(2)
	var still := absf(player.global_position.x - hx0) < 0.05
	var preview := sl.path_im.get_surface_count() > 0 and sl.path_len > 0.5
	check("ONE FINGER, DRAW THEN RELEASE: drawing shows a preview line in slow-mo, HINGE waits",
		sl.state == Slasher.PLAN and still and preview and slow
		and absf(Engine.time_scale - sl.settings.draw_slowmo) < 0.01 and sl.swings == swings0,
		"state=%d moved=%.2f line=%.2f m slow=%s" % [
			sl.state, player.global_position.x - hx0, sl.path_len, slow])

	# lift: the dash
	var plan_len := sl.path_len
	_touch(p0 + Vector2(300, 0), false)
	await steps(2)
	var launched := (sl.state == Slasher.DASH and absf(Engine.time_scale - 1.0) < 0.01
		and sl.swings == swings0 + 1)
	t = 0
	while sl.state == Slasher.DASH and t < 200:
		await steps(1)
		t += 1
	var end2 := sl.path[sl.path.size() - 1]
	var gap2 := Vector2(player.global_position.x - end2.x, player.global_position.z - end2.z).length()
	check("ONE FINGER, DRAW THEN RELEASE: on the lift HINGE dashes along the drawn line at full speed",
		launched and sl.state == Slasher.RECOVER and gap2 < 1.0
		and player.global_position.x > hx0 + plan_len * 0.7,
		"launched=%s line=%.2f m moved=%.2f m end gap=%.2f" % [
			launched, plan_len, player.global_position.x - hx0, gap2])
	for i in 60:
		await steps(1)

	# a tiny wiggle does nothing
	_touch(p0, true)
	_drag(p0 + Vector2(14, 0))
	await steps(1)
	_touch(p0 + Vector2(14, 0), false)
	await steps(2)
	check("ONE FINGER, DRAW THEN RELEASE: a too-short line does nothing",
		sl.state == Slasher.IDLE and sl.path_im.get_surface_count() == 0, "state=%d" % sl.state)

	# a dash line straight through the dummy cuts it (DRAW THEN RELEASE)
	var sp: DummySpawner = main.get("spawner")
	var d := sp.dummy
	if d != null:
		var cuts0 := sl.cuts
		player.teleport(d.global_position + Vector3(0, 0, 2.6))
		rig.snap()
		await steps(3)
		var q0 := Vector2(vp.x * 0.5, vp.y * 0.8)
		var cam := rig.cam
		var up_px := (cam.unproject_position(d.global_position)
			- cam.unproject_position(d.global_position + Vector3(0, 0, 2.6)))
		_touch(q0, true)
		for i in 12:
			_drag(q0 + up_px * 2.2 * float(i + 1) / 12.0)
			await steps(1)
		_touch(q0, false)
		for i in 60:
			await steps(1)
		check("ONE FINGER: the dash cuts what it crosses (DRAW THEN RELEASE)", sl.cuts > cuts0,
			"cuts=%d" % (sl.cuts - cuts0))

	# back to STICK + DRAW
	panel.set_mode(0)
	check("back to STICK + DRAW: the stick is on again",
		not sl.mode_b() and stick.enabled and stick.visible)
	await _settle_slash()
	for i in 40:
		await steps(1)


# the debug WALKER button spawns a slow walking dummy
func _test_walker() -> void:
	var sp: DummySpawner = main.get("spawner")
	var panel: DebugPanel = main.get("panel")
	player.teleport(chapter.spawn)
	await steps(3)
	var n0 := sp.walkers.size()
	panel.walker_btn.pressed.emit()
	await steps(2)
	var w: CyborgDummy = sp.walkers.back() if sp.walkers.size() > n0 else null
	var p0 := w.global_position if w != null else Vector3.ZERO
	await steps(90)
	var moved := w.global_position.distance_to(p0) if w != null and is_instance_valid(w) else 0.0
	check("debug WALKER button spawns a slow walking dummy",
		w != null and w.walking and moved > 0.5 and moved < 3.5, "moved %.2f m in 1.5 s" % moved)


# KAGE on WeaponSocket.R, old sword hidden, outlined + glowing edge, tip never digs in while running
func _test_katana() -> void:
	var pivot := player.get_node("ModelPivot") as PlayerVisual
	var hero := pivot.model
	var sn: Node3D = hero.get("sword_node")
	var ba := sn.get_parent() as BoneAttachment3D if sn != null else null
	var old_hidden := true
	for mi in hero.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) == "Sword" and (mi as MeshInstance3D).visible:
			old_hidden = false
	check("KAGE katana hangs on WeaponSocket.R (identity), the old sword is hidden",
		sn != null and ba != null and ba.bone_name == "WeaponSocket.R"
		and sn.transform.is_equal_approx(Transform3D.IDENTITY) and old_hidden, "sword=%s" % sn)

	# outline + glow
	var mats: Array = hero.get("sword_mats")
	var outlined := not mats.is_empty()
	for m in mats:
		outlined = outlined and (m as BaseMaterial3D).next_pass == hero.get("outline")
	var glowing := 0
	if sn != null:
		for n in sn.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			for si in mi.mesh.get_surface_count():
				var m := mi.get_active_material(si) as BaseMaterial3D
				if m != null and m.emission_enabled:
					glowing += 1
	var bl: float = hero.get("blade_len")
	check("katana: body outline on the steel, cobalt edge and white-hot line still glow, about 1 m long",
		outlined and glowing >= 2 and bl > 0.95 and bl < 1.2,
		"outlined=%s glowing=%d blade=%.2f m" % [outlined, glowing, bl])

	# run for a while: the tip must stay above the ground (the Run clip alone dips it about 0.14 m)
	var sp: SwingPose = hero.get("swing_pose")
	player.teleport(Vector3(-9.5, 0, 9.0))
	await steps(5)
	sp.min_tip_y = 99.0
	player.use_override = true
	player.override_input = Vector2(1, 0)
	await steps(70)
	player.override_input = Vector2.ZERO
	await steps(10)
	player.use_override = false
	check("katana: the tip clears the ground while running (hand lifted, blade not shortened)",
		sp.min_tip_y > 0.02 and sp.min_tip_y < 10.0, "lowest tip %.3f m" % sp.min_tip_y)

	# the slash trail is as long as the blade
	var sl := _sl()
	check("slash trail length follows the katana", absf(sl.blade_len() - bl) < 0.001,
		"trail blade=%.2f" % sl.blade_len())


# calm ground: one even tan, all variation scaled by ONE theme value (+ slider)
func _test_ground_calm() -> void:
	var th := JunkTheme.get_default()
	var panel: DebugPanel = main.get("panel")
	var g := th.ground_a
	var lum := g.r * 0.3 + g.g * 0.5 + g.b * 0.2
	var sat := (maxf(g.r, maxf(g.g, g.b)) - minf(g.r, minf(g.g, g.b))) / maxf(g.r, maxf(g.g, g.b))
	check("ground: mid-tone dusty tan, low saturation, subtle variation",
		lum > 0.45 and lum < 0.7 and sat < 0.32 and th.sweep <= 0.06
		and absf(1.0 - th.damp_tint.v) < 0.08 and th.gravel_density < 0.15,
		"lum=%.2f sat=%.2f sweep=%.3f" % [lum, sat, th.sweep])

	# GROUND VAR slider
	var s := panel.sliders["ground_var"] as FSlider
	s.set_from_ratio(0.0)
	var flat := Looks.ground_variation()
	s.set_from_ratio(0.5)
	var back := Looks.ground_variation()
	check("GROUND VAR slider scales all ground variation live (one theme value)",
		flat < 0.001 and absf(back - 1.0) < 0.001
		and panel.copy_values_text().contains("ground=1.00"),
		"0 -> %.2f, mid -> %.2f" % [flat, back])


# ---- junk: bounce, clang, stun


# an open spot (nothing solid within r, robots farther than r + 1.5 m), or INF
func _open_spot(r: float, skip := Vector3.INF) -> Vector3:
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	q.shape = s
	q.collision_mask = 1
	var ex: Array[RID] = [player.get_rid()]
	q.exclude = ex
	for gz in range(-10, 11):
		for gx in range(-9, 10):
			var p := Vector3(gx, 0, gz)
			if skip != Vector3.INF and p.distance_to(skip) < r * 2.0 + 1.0:
				continue
			q.transform = Transform3D(Basis(), p + Vector3(0, 0.7, 0))
			var ok := true
			for h in space.intersect_shape(q, 16):
				if Slasher.junk_of(h["collider"]) != null or h["collider"] is RigidBody3D:
					ok = false
			for d in _sl()._targets():
				if Vector2(d.global_position.x - p.x, d.global_position.z - p.z).length() < r + 1.5:
					ok = false
			if ok:
				return p
	return Vector3.INF


# a real crate prop placed at `at` for a test
func _test_crate(at: Vector3) -> JunkProp:
	var c := (load("res://props/crate.tscn") as PackedScene).instantiate() as JunkProp
	c.name = "TestCrate"
	chapter.add_child(c)
	c.global_position = at
	return c


# HINGE at p facing north (-Z), idle, ready to swing
func _stand(p: Vector3) -> void:
	await _settle_slash()
	_sl().set_mode(0)
	_sl().set_style(0)
	player.teleport(p)
	player.facing = 0.0
	(player.get_node("ModelPivot") as Node3D).rotation.y = 0.0
	rig.snap()
	await steps(20)


# straight line left to right, `ahead` m north of HINGE, then lift
func _swing_across(ahead: float, half := 1.8) -> void:
	await _draw_line(_seg(Vector3(-half, 0, -ahead), Vector3(half, 0, -ahead), 12))


# wait for a slasher state, true if it got there
func _wait_state(st: int, max_frames := 400) -> bool:
	var sl := _sl()
	for i in max_frames:
		if sl.state == st:
			return true
		await steps(1)
	return sl.state == st


# a swing into a crate: bounce at the contact, sparks + kick, stun, recoil, dizzy stars
func _test_clang_crate() -> void:
	var sl := _sl()
	var p := _open_spot(3.2)
	check("clang: an open spot for the junk tests", p != Vector3.INF, "spot=%s" % p)
	if p == Vector3.INF:
		return
	var crate := _test_crate(p + Vector3(0, 0, -1.7))
	await _stand(p)

	# swing into it
	var b0 := sl.bounces
	var c0 := sl.cuts
	var stops0 := sl.juice.hitstops
	var bursts0 := sl.clang.bursts
	await _swing_across(1.5)
	var hit := await _wait_state(Slasher.STUN, 200)
	var lc := sl.last_clang
	var tip_c: Vector3 = lc.get("tip", Vector3.ZERO)
	# the tip at the contact must still be outside the crate (the swing stopped at the touch)
	var local := crate.global_transform.affine_inverse() * tip_c
	var inside := absf(local.x) < 0.5 - 0.02 and absf(local.z) < 0.5 - 0.02 and local.y < 1.0
	var at: Vector3 = lc.get("at", Vector3.ZERO)
	var at_l := crate.global_transform.affine_inverse() * at
	var on_surface := absf(at_l.x) <= 0.56 and absf(at_l.z) <= 0.56
	check("clang: a swing into a crate stops at the contact (bounce, not a cut)",
		hit and sl.bounces == b0 + 1 and lc.get("prop") == crate
		and sl.swing_s < sl.stroke.length * 0.7 and not inside and on_surface and sl.cuts == c0,
		"s=%.2f / %.2f tip local=%s at local=%s" % [sl.swing_s, sl.stroke.length, local, at_l])
	check("clang: sparks, flash, hit-stop and camera kick",
		sl.clang.bursts == bursts0 + 1 and sl.clang.last_spark_count >= 8
		and sl.juice.hitstops > stops0 and sl.juice._shake_amp > 0.05 and sl.clang_sound == null,
		"sparks=%d hitstops=%d shake=%.2f" % [
			sl.clang.last_spark_count, sl.juice.hitstops - stops0, sl.juice._shake_amp])

	# the stun: game time from the contact until HINGE is free again
	var from_tip := sl._bounce_from
	var mdir := sl._bounce_dir
	var stun_game := 0.0
	var max_back := 0.0
	var stars := false
	var wobble := 0.0
	for i in 600:
		if sl.state != Slasher.STUN:
			break
		await steps(1)
		if sl.state == Slasher.STUN:
			stun_game += sl.get_physics_process_delta_time()
		max_back = maxf(max_back, (sl.tip_rel - from_tip).dot(-mdir))
		stars = stars or (sl.clang.dizzy_on() and sl.clang.stars.size() >= 3 and sl.clang.stars[0].visible)
		wobble = maxf(wobble, sl.pose().stagger)
	var stun_ok := (absf(stun_game + sl.get_physics_process_delta_time() - sl.settings.stun_time) < 0.035
		or absf(stun_game - sl.settings.stun_time) < 0.035)
	check("clang: HINGE is stunned for STUN TIME (0.3 s) and then free",
		absf(sl.settings.stun_time - 0.3) < 0.001 and stun_ok and sl.state == Slasher.IDLE
		and not player.stunned, "stunned %.3f s of game time" % stun_game)
	check("clang: the blade recoils back along the line, the body wobbles, dizzy stars",
		max_back > 0.3 and wobble > 0.3 and stars and not sl.clang.dizzy_on()
		and sl.pose().stagger == 0.0,
		"recoil=%.2f m wobble=%.2f stars=%s" % [max_back, wobble, stars])
	crate.queue_free()
	await steps(2)


# stick and draw input do nothing while stunned, both work again after
func _test_clang_input_ignored() -> void:
	var sl := _sl()
	var p := _open_spot(3.2)
	if p == Vector3.INF:
		return
	var crate := _test_crate(p + Vector3(0, 0, -1.7))
	await _stand(p)
	await _swing_across(1.5)
	await _wait_state(Slasher.STUN, 200)
	var pos0 := player.global_position
	var face0 := player.facing
	var swings0 := sl.swings

	# the stick (the test drives the same input the stick gives) and a new stroke while stunned
	player.use_override = true
	player.override_input = Vector2(1, 0)
	_touch(_px(Vector3(-1.0, 0, 0.8)), true)
	var ignored := true
	var frames := 0
	for i in 600:
		if sl.state != Slasher.STUN:
			break
		_drag(_px(Vector3(-1.0 + 0.1 * (i % 20), 0, 0.8)))
		await steps(1)
		frames += 1
		if sl.state == Slasher.STUN:
			ignored = (ignored and player.move_input.length() < 0.001 and sl.swings == swings0
				and absf(wrapf(player.facing - face0, -PI, PI)) < 0.05)
	var moved_in_stun := Vector2(player.global_position.x - pos0.x,
		player.global_position.z - pos0.z).length()
	_touch(_px(Vector3(0.5, 0, 0.8)), false)
	await steps(2)
	check("clang: stick and draw input are ignored during the stun",
		ignored and moved_in_stun < 0.03 and sl.swings == swings0 and sl.state == Slasher.IDLE,
		"moved %.3f m in %d frames, swings +%d, state=%d ignored=%s" % [
			moved_in_stun, frames, sl.swings - swings0, sl.state, ignored])

	# free again: the same stick input moves him, a new stroke draws
	await steps(20)
	var moved_after := player.global_position.distance_to(pos0)
	player.override_input = Vector2.ZERO
	player.use_override = false
	await steps(10)
	_touch(_px(Vector3(-0.8, 0, -0.8)), true)
	_drag(_px(Vector3(0.0, 0, -1.2)))
	await steps(1)
	var draws := sl.state == Slasher.DRAW
	_touch(_px(Vector3(0.0, 0, -1.2)), false)
	await _wait_idle(400)
	check("clang: after the stun HINGE moves and swings again", moved_after > 0.2 and draws,
		"moved %.2f m, new stroke=%s" % [moved_after, draws])
	crate.queue_free()
	await _settle_slash()


# first pushable body whose prop script path contains `kind`
func _pushable(kind: String) -> RigidBody3D:
	for n in get_tree().get_nodes_in_group("pushable"):
		var rb := n as RigidBody3D
		var jp := Slasher.junk_of(rb)
		if rb == null or jp == null:
			continue
		var path := (jp.get_script() as Script).resource_path
		if path.contains(kind):
			return rb
	return null


# move a rigid body (keeps its height) and stop it
func _place_rb(rb: RigidBody3D, at: Vector3) -> void:
	rb.global_position = Vector3(at.x, rb.global_position.y, at.z)
	rb.linear_velocity = Vector3.ZERO
	rb.angular_velocity = Vector3.ZERO
	rb.sleeping = false


# one swing through the dummy then a drum: cut first, then the clang + a shove
func _test_clang_dummy_then_barrel() -> void:
	var sl := _sl()
	var d := sl.spawner.dummy if sl.spawner != null else null
	var barrel := _pushable("barrel")
	var p := _open_spot(3.2)
	check("clang: a pushable drum and the dummy for the combo test",
		barrel != null and d != null and p != Vector3.INF)
	if barrel == null or d == null or p == Vector3.INF:
		return
	var home := barrel.global_position
	var d_home := d.global_position
	_place_rb(barrel, p + Vector3(1.0, 0, -1.6))
	d.global_position = p + Vector3(-0.7, 0, -1.5)
	await _stand(p)

	# record the order of cut / clang events through one swing
	var order: Array[String] = []
	var on_cut := func(_dd: CyborgDummy, _r: String) -> void: order.append("cut")
	var on_clang := func(_a: Vector3, _p: Node3D, _k: float) -> void: order.append("clang")
	sl.cut.connect(on_cut)
	sl.clanged.connect(on_clang)
	var b0 := sl.bounces
	var start := barrel.global_position
	await _swing_across(1.5, 1.9)
	await _wait_state(Slasher.STUN, 200)
	await _wait_idle(600)   # the clang hit-stop is real time: let the game clock run past the stun
	await steps(20)
	sl.cut.disconnect(on_cut)
	sl.clanged.disconnect(on_clang)

	var first_cut := order.find("cut")
	var clang_at := order.find("clang")
	var cut_after := order.slice(clang_at + 1).has("cut") if clang_at >= 0 else false
	check("clang: one swing through a dummy then a drum cuts the dummy, then bounces off the drum",
		first_cut >= 0 and clang_at > first_cut and not cut_after and sl.bounces == b0 + 1
		and sl.last_clang.get("collider") == barrel, "order=%s" % [order])

	# the shove
	var moved := barrel.global_position - start
	moved.y = 0.0
	check("clang: a pushable drum gets a shove along the swing",
		moved.length() > 0.12 and moved.x > 0.05 and sl.shoves > 0,
		"moved %.2f m %s" % [moved.length(), moved])

	# put things back
	await _wait_idle(400)
	_place_rb(barrel, home)
	if is_instance_valid(d) and d.alive:
		d.global_position = d_home
	await _settle_slash()


# FAR CUT: a line started past the ring, he ninja dashes out, cuts it, dashes back to his spot
func _test_far_cut() -> void:
	var sl := _sl()
	await _settle_slash()
	player.teleport(Vector3(-4.0, 0, 7.5))
	player.facing = 0.0
	rig.snap()
	await steps(40)
	var home := Vector3(player.global_position.x, 0, player.global_position.z)
	var swings0 := sl.swings
	await _draw_line(_seg(Vector3(-0.9, 0, -3.6), Vector3(0.9, 0, -3.8), 10))
	var went := 0.0
	var traveled := false
	var homed := false
	for i in 400:
		await steps(1)
		var p := Vector3(player.global_position.x, 0, player.global_position.z)
		went = maxf(went, p.distance_to(home))
		traveled = traveled or sl.state == Slasher.TRAVEL
		homed = homed or sl.state == Slasher.HOME
		if i > 10 and sl.state == Slasher.IDLE:
			break
	var back := Vector3(player.global_position.x, 0, player.global_position.z).distance_to(home)
	check("FAR CUT: a line past the ring, he ninja dashes out, cuts it, and dashes back to his spot",
		traveled and homed and sl.swings > swings0 and went > 1.0 and back < 0.3,
		"went out %.2f m, ended %.2f m from his spot, swings %d, travel=%s home=%s" % [
			went, back, sl.swings - swings0, traveled, homed])
	await _settle_slash()


# a single lying tyre is below JUNK HEIGHT, the blade swings over it
func _test_clang_tyre() -> void:
	var sl := _sl()
	var tyre := _pushable("tire_stack")
	var p := _open_spot(3.2)
	if tyre == null or p == Vector3.INF:
		check("clang: a single pushable tyre", false, "tyre=%s spot=%s" % [tyre, p])
		return
	var home := tyre.global_position
	_place_rb(tyre, p + Vector3(0.4, 0, -1.6))
	await _stand(p)
	var top := sl.top_height(tyre)
	var b0 := sl.bounces
	var s0 := sl.shoves
	var start := tyre.global_position

	# swing, note any stun, did it run the full line
	await _swing_across(1.6)
	var stunned := false
	for i in 120:
		await steps(1)
		stunned = stunned or sl.state == Slasher.STUN
		if sl.state == Slasher.RECOVER or sl.state == Slasher.IDLE:
			break
	var full := sl.swing_s >= sl.stroke.length * 0.95
	await _wait_idle(400)
	await steps(10)
	var moved := Vector2(tyre.global_position.x - start.x, tyre.global_position.z - start.z)
	check("junk height: a single lying tyre (below the knee) does NOT stop the blade, it swings over it",
		top < sl.settings.clang_height and not stunned and sl.bounces == b0 and sl.shoves == s0
		and full and moved.length() < 0.05,
		"tyre top %.2f m < %.2f m, stunned=%s swing %.2f / %.2f moved %.2f m" % [
			top, sl.settings.clang_height, stunned, sl.swing_s, sl.stroke.length, moved.length()])
	_place_rb(tyre, home)
	await _settle_slash()


# a real tyre stack of `count` tyres placed at `at` for a test
func _test_tyres(at: Vector3, count: int) -> JunkProp:
	var t := (load("res://props/tire_stack.tscn") as PackedScene).instantiate() as JunkProp
	t.name = "TestTyres%d" % count
	t.set("count", count)
	chapter.add_child(t)
	t.global_position = at
	return t


# stacked tyres reach above the knee, so they clang
func _test_clang_tyre_stack() -> void:
	var sl := _sl()
	var p := _open_spot(3.2)
	if p == Vector3.INF:
		return
	var stack := _test_tyres(p + Vector3(0.4, 0, -1.6), 3)
	await _stand(p)
	var top := sl.top_height(stack.body)
	var b0 := sl.bounces
	await _swing_across(1.6)
	var hit := await _wait_state(Slasher.STUN, 200)
	check("junk height: STACKED tyres (above the knee) stop the blade with a clang",
		top >= sl.settings.clang_height and hit and sl.bounces == b0 + 1
		and sl.last_clang.get("prop") == stack and sl.swing_s < sl.stroke.length * 0.8,
		"stack top %.2f m, s=%.2f / %.2f" % [top, sl.swing_s, sl.stroke.length])
	await _wait_idle(600)
	stack.queue_free()
	await _settle_slash()


# only junk the blade really reaches: high JUNK HEIGHT passes over a crate's low ray,
# but a really low blade still clips a lying tyre
func _test_clang_low_swing() -> void:
	var sl := _sl()
	var p := _open_spot(3.2)
	if p == Vector3.INF:
		return
	var tyre := _test_tyres(p + Vector3(0.4, 0, -1.6), 1)
	await steps(2)
	var space := player.get_world_3d().direct_space_state
	var gy := player.global_position.y

	# a high blade (0.8 m) passing over the tyre: no contact
	var hi := sl.prop_contact(p + Vector3(-0.3, gy + 1.0, -0.3), p + Vector3(-1.8, gy + 0.8, -1.6),
		p + Vector3(0.3, gy + 1.0, -0.3), p + Vector3(1.8, gy + 0.8, -1.6))

	# a really low blade (tip 0.15 m, hand 0.35 m, a deep crouch): it clips the tyre
	var lo := sl.prop_contact(p + Vector3(-0.3, gy + 0.35, -0.6),
		p + Vector3(-1.8, gy + 0.15, -1.6), p + Vector3(0.3, gy + 0.35, -0.6),
		p + Vector3(1.8, gy + 0.15, -1.6))
	check("junk height: a blade passing over a lying tyre is clear; a blade that really goes that low clips it",
		hi.is_empty() and not lo.is_empty() and lo.get("prop") == tyre and space != null,
		"high=%s low=%s" % [not hi.is_empty(), not lo.is_empty()])
	tyre.queue_free()
	await steps(2)


# a thin 8 cm post as junk: a light pole with its collision swapped for a thin cylinder
func _thin_post(at: Vector3) -> JunkProp:
	var jp := (load("res://props/light_pole.tscn") as PackedScene).instantiate() as JunkProp
	jp.name = "TestPost"
	chapter.add_child(jp)
	jp.global_position = at
	for c in jp.body.get_children():
		if c is CollisionShape3D:
			jp.body.remove_child(c)
			c.free()
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 0.04
	cy.height = 2.5
	cs.shape = cy
	cs.position = Vector3(0, 1.25, 0)
	jp.body.add_child(cs)
	return jp


# a fast blade never skips through a thin post
func _test_clang_no_tunnel() -> void:
	var sl := _sl()
	var p := _open_spot(3.2)
	if p == Vector3.INF:
		return
	var post := _thin_post(p + Vector3(0.3, 0, -1.5))
	await steps(3)

	# the sweep itself: one 3.8 m jump past the post in a single frame
	var h0 := p + Vector3(-0.3, 1.0, -0.3)
	var h1 := p + Vector3(0.3, 1.0, -0.3)
	var t0 := p + Vector3(-1.9, 0.8, -1.5)
	var t1 := p + Vector3(1.9, 0.8, -1.5)
	var space := player.get_world_3d().direct_space_state
	var naive := sl._junk_ray(space, h0, t0).is_empty() and sl._junk_ray(space, h1, t1).is_empty()
	var c := sl.prop_contact(h0, t0, h1, t1)
	check("no tunnelling: the blade sweep finds an 8 cm post inside one 3.8 m frame jump",
		naive and not c.is_empty() and c.get("prop") == post and float(c.get("f", 1.0)) < 0.7,
		"found=%s f=%.2f" % [not c.is_empty(), float(c.get("f", -1.0))])

	# a real swing at the fastest SWING SPEED (60 m/s, full ease = the fastest peak)
	var speed0 := sl.settings.swing_speed
	var ease0 := sl.settings.swing_ease
	await _stand(p)
	sl.settings.swing_speed = 60.0
	sl.settings.swing_ease = 1.0
	var b0 := sl.bounces
	await _swing_across(1.5, 1.9)
	var hit := await _wait_state(Slasher.STUN, 200)

	# where the post sits along the line (the tip must not have passed it)
	var post_s := 1.9 + 0.3
	check("no tunnelling: a max-speed swing still stops at a thin post",
		hit and sl.bounces == b0 + 1 and sl.last_clang.get("prop") == post
		and sl.swing_s <= post_s + 0.12,
		"s=%.2f post at %.2f speed=%.0f m/s" % [
			sl.swing_s, post_s, float(sl.last_clang.get("speed", 0.0))])

	# put the settings back
	await _wait_idle(400)
	sl.settings.swing_speed = speed0
	sl.settings.swing_ease = ease0
	post.queue_free()
	await _settle_slash()


# clang sliders exist and land in COPY VALUES
func _test_clang_settings() -> void:
	var sl := _sl()
	var st := load("res://settings/slash.tres") as SlashSettings
	var panel: DebugPanel = main.get("panel")
	var missing := []
	for k in ["stun_time", "bounce_strength", "clang_hitstop_ms", "sparks"]:
		if not panel.slash_sliders.has(k):
			missing.append(k)
	var txt := sl.settings.copy_text()
	check("clang sliders in the SLASH panel (STUN TIME, BOUNCE STRENGTH, CLANG HIT-STOP, SPARKS) and COPY VALUES",
		missing.is_empty() and absf(st.stun_time - 0.3) < 0.001 and txt.contains("stun_time=0.30")
		and txt.contains("bounce_strength=") and txt.contains("clang_hitstop_ms=")
		and txt.contains("sparks="), "missing=%s" % [missing])
