extends Node
## Headless tests. Run:
## "<godot console exe>" --headless --path . --fixed-fps 60 res://tests/tests.tscn.
## Prints PASS / FAIL per test and exits with code 0 (all passed) or 1.

var passed := 0
var failed := 0
var main: Node
var chapter: JunkyardChapter
var player: Player
var rig: CamRig
const R := 0.38   # Player radius (scenes/player.tscn).


func _ready() -> void:
	Player.ensure_actions()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	chapter = main.get_node("Junkyard")
	player = main.get_node("Player")
	rig = main.get_node("CamRig")
	while not chapter.is_built or main.get("panel") == null or not main.get("boot_done"):
		await get_tree().process_frame
	for i in 10:
		await get_tree().physics_frame
	check("theme loads and OUTLINE ON is the default", JunkTheme.get_default().resource_path == "res://themes/junkyard.tres" and Looks.outline_on and Looks.solid().next_pass != null and Looks.solid().diffuse_mode == BaseMaterial3D.DIFFUSE_TOON, "path=%s on=%s" % [JunkTheme.get_default().resource_path, Looks.outline_on])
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
	print("TESTS: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func check(name: String, ok: bool, detail := "") -> void:
	if ok:
		passed += 1
		print("PASS ", name, ("  (" + detail + ")") if detail != "" else "")
	else:
		failed += 1
		print("FAIL ", name, "  ", detail)


func steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func drive(dir: Vector2, frames: int) -> void:
	player.use_override = true
	player.override_input = dir
	await steps(frames)
	player.override_input = Vector2.ZERO
	await steps(12)
	player.use_override = false


func _test_fence_orientation() -> void:
	var lay := chapter.layout_root
	var w := lay.get_node("FenceWest") as Node3D
	var n := lay.get_node("FenceNorth") as Node3D
	# The yard side of a fence run is its local +Z.
	var ok_w := w.global_transform.basis.z.dot(Vector3.RIGHT) > 0.99
	var ok_n := n.global_transform.basis.z.dot(Vector3.BACK) > 0.99
	check("fence runs face into the yard", ok_w and ok_n, "west z=%s north z=%s" % [w.global_transform.basis.z, n.global_transform.basis.z])
	await steps(1)


func _test_wall_blocks() -> void:
	# Clear lane at x = 3 up to the north fence.
	player.teleport(Vector3(3.0, 0, -10.0))
	await steps(2)
	await drive(Vector2(0, -1), 150)
	var z := player.position.z
	var limit := -chapter.arena_size.y * 0.5 + R
	check("north wall blocks the player", z >= limit - 0.03 and z < limit + 0.25, "z=%.3f limit=%.3f" % [z, limit])
	# East wall.
	player.teleport(Vector3(6.0, 0, 5.85))
	await steps(2)
	await drive(Vector2(1, 0), 150)
	var x := player.position.x
	var xl := chapter.arena_size.x * 0.5 - R
	check("east wall blocks the player", x <= xl + 0.03, "x=%.3f limit=%.3f" % [x, xl])
	check("height never changes against walls", absf(player.position.y) < 0.001, "y=%.4f" % player.position.y)


func _crate_local_gap(crate: Node3D, size: float) -> float:
	var local := crate.global_transform.affine_inverse() * player.global_position
	var dx := absf(local.x) - size * 0.5
	var dz := absf(local.z) - size * 0.5
	if dx > 0.0 and dz > 0.0:
		return Vector2(dx, dz).length()
	return maxf(dx, dz)


func _test_crate_blocks() -> void:
	var crate := chapter.layout_root.get_node("Crate_A") as Node3D
	var size: float = crate.get("size")
	var c := crate.global_position
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(0.7, 0.7)]:
		var dir: Vector2 = d.normalized()
		player.teleport(Vector3(c.x - dir.x * 2.2, 0, c.z - dir.y * 2.2))
		await steps(2)
		await drive(dir, 120)
		var gap := _crate_local_gap(crate, size)
		check("crate blocks from %s" % dir, gap >= R - 0.04 and absf(player.position.y) < 0.001, "gap=%.3f y=%.4f" % [gap, player.position.y])


func _test_low_crate_isolated() -> void:
	# A crate only 0.4 m tall: the old game let you walk over boxes, this must never happen.
	var crate_scene: PackedScene = load("res://props/crate.tscn")
	var low := crate_scene.instantiate() as Node3D
	low.set("size", 0.4)
	low.position = Vector3(-3.0, 0, 11.5)
	chapter.layout_root.add_child(low)
	await steps(2)
	player.teleport(Vector3(-5.0, 0, 11.5))
	await steps(2)
	await drive(Vector2(1, 0), 120)
	var gap := _crate_local_gap(low, 0.4)
	check("a low 0.4 m crate still blocks (no stepping over)", gap >= R - 0.04 and player.position.x < -3.0, "gap=%.3f x=%.3f y=%.4f" % [gap, player.position.x, player.position.y])
	low.queue_free()
	await steps(2)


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
	check("40 s random walk: never leaves the yard or changes height", out_of_bounds == 0, "frames=%d" % out_of_bounds)


func _test_push_barrel() -> void:
	var holder := chapter.layout_root.get_node("BarrelPush4") as Node3D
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


func _test_camera_presets() -> void:
	var panel: DebugPanel = main.get("panel")
	for pair in [["TOP 90", 90.0], ["STEEP 70", 70.0], ["ARCHERO 55", 55.0]]:
		(panel.preset_buttons[pair[0]] as Button).pressed.emit()
		rig.apply()
		var want: float = pair[1]
		var got := rig.measured_pitch()
		check("preset %s sets pitch" % pair[0], absf(got - want) < 0.5 and absf(rig.settings.pitch - want) < 0.01, "camera looks %.2f deg down" % got)
	# Slider drives the camera live.
	var s := panel.sliders["pitch"] as FSlider
	s.set_from_ratio(1.0)
	check("pitch slider at max = 90 deg", absf(rig.measured_pitch() - 90.0) < 0.5, "%.2f" % rig.measured_pitch())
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
	var z0 := player.position.z
	Input.action_press("move_up")
	await steps(30)
	Input.action_release("move_up")
	await steps(15)
	var dz := player.position.z - z0
	check("keyboard (W / up arrow) moves the player up the screen", dz < -1.0, "dz=%.2f" % dz)
	await steps(15)
	check("player stops after keys are released", player.velocity.length() < 0.2, "v=%.3f" % player.velocity.length())


func _test_joystick_moves() -> void:
	var stick: FloatStick = main.get("stick")
	player.teleport(chapter.spawn)
	await steps(5)
	var vp := stick.size
	var start := stick.base_center()
	check("joystick base sits in the bottom-left corner", start.x < vp.x * 0.3 and start.y > vp.y * 0.75, "base=%s vp=%s" % [start, vp])
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = start
	t.pressed = true
	stick.handle_event(t)
	var d := InputEventScreenDrag.new()
	d.index = 0
	d.position = start + Vector2(0, -stick.radius_px() * 0.9)
	stick.handle_event(d)
	check("joystick drag gives full output", stick.output.length() > 0.99 and stick.output.y < -0.99, "out=%s" % stick.output)
	var z0 := player.position.z
	await steps(30)
	var dz := player.position.z - z0
	check("joystick moves the player up the screen", dz < -1.0, "dz=%.2f" % dz)
	# Dragging far past the rim: the base stays put (fixed stick), the output stays full.
	d.position = start + Vector2(0, -stick.radius_px() * 3.0)
	stick.handle_event(d)
	check("joystick base stays fixed (never follows the thumb)", stick.base.distance_to(start) < 0.5 and stick.output.y < -0.99, "base=%s start=%s" % [stick.base, start])
	# Tiny drag inside the dead zone = no movement.
	d.position = start + Vector2(stick.radius_px() * 0.08, 0)
	stick.handle_event(d)
	check("joystick dead zone", stick.output == Vector2.ZERO, "out=%s" % stick.output)
	t.pressed = false
	stick.handle_event(t)
	check("joystick release", not stick.active() and stick.output == Vector2.ZERO)
	# A touch on the right half (or far from the base) is not the joystick.
	var t2 := InputEventScreenTouch.new()
	t2.index = 1
	t2.position = Vector2(vp.x * 0.8, vp.y * 0.75)
	t2.pressed = true
	var t2b := InputEventScreenTouch.new()
	t2b.index = 1
	t2b.position = Vector2(vp.x * 0.25, vp.y * 0.35)
	t2b.pressed = true
	check("right half / far touches do not grab the joystick", not stick.handle_event(t2) and not stick.handle_event(t2b) and not stick.active())
	# A touch on the CAMERA button is not the joystick.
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
	check("copy text (ARCHERO 55 is the default camera)", txt.begins_with("cam pitch=55 dist=19.0 fov=42 smooth=0.12"), txt)
	panel.set_outline(false)
	check("outline toggle off", not Looks.outline_on and Looks.solid().next_pass == null)
	panel.set_outline(true)
	check("outline toggle on", Looks.outline_on and Looks.solid().next_pass != null)


func _test_outline_width() -> void:
	var th := JunkTheme.get_default()
	check("theme outline is thin (0.02 to 0.04 m)", th.outline_width >= 0.02 and th.outline_width <= 0.04 and absf(Looks.outline_width() - th.outline_width) < 0.0001, "theme=%.3f live=%.3f" % [th.outline_width, Looks.outline_width()])
	var panel: DebugPanel = main.get("panel")
	var s := panel.sliders["outline_width"] as FSlider
	s.set_from_ratio(0.5)
	var w := Looks.outline_width()
	check("LINE WIDTH slider sets the outline live", absf(w - 0.04) < 0.0015, "w=%.3f" % w)
	check("copy text has the outline width", panel.copy_values_text().contains("width=%.3f" % w), panel.copy_values_text())
	Looks.set_outline_width(th.outline_width)
	panel.sync()
	# Small props get a thinner line than big ones (multiplier in the vertex alpha).
	var lay := chapter.layout_root
	var a_crate := _mesh_alpha(lay.get_node("Crate_A"))
	var a_cont := _mesh_alpha(lay.get_node("ContainerRed"))
	check("outline scales with prop size", a_crate > 0.2 and a_crate < a_cont and a_cont <= 0.63, "crate=%.2f container=%.2f" % [a_crate, a_cont])
	var c := lay.get_node("Crate_A") as JunkProp
	c.outline_scale = 2.0
	var a2 := _mesh_alpha(c)
	c.outline_scale = 1.0
	check("per-prop outline_scale multiplies it", absf(a2 - a_crate * 2.0) < 0.02, "x1=%.2f x2=%.2f" % [a_crate, a2])


func _mesh_alpha(n: Node) -> float:
	var jp := n as JunkProp
	var cols: PackedColorArray = jp.mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	return cols[0].a


func _test_prop_models() -> void:
	# Every modelled part loads, and the solid props stay inside the triangle budget.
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
	for pair in [["light_pole", "base"], ["light_pole", "shaft"], ["light_pole", "head"], ["light_pole", "glass"],
			["ground_decals", "a_oil"], ["ground_decals", "a_halo"], ["ground_decals", "b_oil"], ["ground_decals", "stain_a"],
			["ground_decals", "stain_b"], ["ground_decals", "tracks"], ["scrap_heap", "bit_rim"]]:
		if PropArt.tri_count(pair[0], pair[1]) <= 0:
			bad.append("%s/%s missing" % pair)
	check("all prop models load, solid props 150-1600 triangles", bad.is_empty(), str(bad) if not bad.is_empty() else ", ".join(counts))
	# The slot data decodes cleanly: tyres are rubber with no rust, cars have glass, crates are wood.
	var tyre := PropArt.part("tyre", "tyre")
	var rubber_only := true
	var rust_sum := 0.0
	for i in (tyre["slot"] as PackedInt32Array).size():
		rubber_only = rubber_only and tyre["slot"][i] == PropArt.RUBBER
		rust_sum += tyre["rust"][i]
	var car := PropArt.part("car_shell", "car_a")
	var has_glass := (car["slot"] as PackedInt32Array).has(PropArt.GLASS) and (car["slot"] as PackedInt32Array).has(PropArt.MAIN)
	check("model slot data decodes (tyre = rubber, no rust; car has paint + glass)", rubber_only and rust_sum < 0.001 and has_glass, "rubber=%s rust=%.3f glass=%s" % [rubber_only, rust_sum, has_glass])
	# Every solid prop in the layout is still ONE mesh with the shared material, and has collision.
	var props := 0
	var ok := true
	var why := ""
	for n in chapter.layout_root.get_children():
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
	check("every prop: one shared-material mesh + collision", ok and props > 40, "props=%d %s" % [props, why])
	# The car collision box covers the model.
	var car1 := chapter.layout_root.get_node("Car1") as JunkProp
	var box := car1.mesh_instance.mesh.get_aabb()
	var cs: CollisionShape3D
	for c in car1.body.get_children():
		if c is CollisionShape3D:
			cs = c
	var bs := (cs.shape as BoxShape3D).size
	check("car collision fits the model", bs.x > box.size.x - 0.4 and bs.z > box.size.z - 0.4 and bs.y > 0.9, "mesh=%s box=%s" % [box.size, bs])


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
	var clean := _avg_col(bar)
	bar.rust = 1.0
	var rusty := _avg_col(bar)
	check("rust amount turns the model toward rust", rusty.r - rusty.b > clean.r - clean.b + 0.05, "clean=%s rusty=%s" % [clean, rusty])
	bar.rust = 0.0
	bar.tint = Color(0.5, 0.5, 0.5)
	var tinted := _avg_col(bar)
	check("tint darkens the main colour", tinted.b < clean.b * 0.85, "clean=%s tinted=%s" % [clean, tinted])
	bar.queue_free()


func _test_decals() -> void:
	var n := 0
	var ok := true
	for c in chapter.layout_root.get_children():
		if c.get_script() == load("res://props/scripts/ground_decal.gd"):
			n += 1
			for k in c.get_children():
				if k is CollisionObject3D:
					ok = false
				if k is MeshInstance3D and ((k as MeshInstance3D).material_override != Looks.ground() or (k as MeshInstance3D).mesh.get_surface_count() != 1):
					ok = false
	check("ground decals: matte, one mesh, no collision", ok and n >= 4, "decals=%d" % n)


func _test_hero() -> void:
	var pivot := player.get_node("ModelPivot") as PlayerVisual
	var hero := pivot.model
	check("HINGE is the player model", hero != null and hero.has_method("set_move_amount") and hero.get("tree") != null, "model=%s" % hero)
	if hero == null or hero.get("tree") == null:
		return
	var anim: AnimationPlayer = hero.get("anim")
	check("HINGE has Idle and Run clips, looping", anim.has_animation("Idle") and anim.has_animation("Run") and anim.get_animation("Run").loop_mode == Animation.LOOP_LINEAR)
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
	check("Idle/Run blend follows the speed", idle_b < 0.05 and run_b > 0.9 and back_b < 0.1, "idle=%.2f run=%.2f stopped=%.2f" % [idle_b, run_b, back_b])
	var sword := false
	for mi in hero.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) == "Sword" and (mi as MeshInstance3D).skin != null:
			sword = true
	var skel := hero.find_children("*", "Skeleton3D", true, false)
	var socket := skel.size() > 0 and (skel[0] as Skeleton3D).find_bone("WeaponSocket.R") >= 0
	check("sword is skinned to the rig (WeaponSocket.R)", sword and socket, "sword=%s socket=%s" % [sword, socket])
	# Outline: thin, tied to the theme width / slider, off with OUTLINE OFF.
	var body: StandardMaterial3D = hero.get("body_mat")
	# Px for a 1920 px tall screen (the headless window is tiny).
	var k := 1920.0 / float(hero.get_viewport().size.y)
	var px: float = hero.call("outline_px") * k
	Looks.set_outline_width(0.06)
	var px2: float = hero.call("outline_px") * k
	Looks.set_outline_width(JunkTheme.get_default().outline_width)
	check("hero outline is thin and follows the outline width", body.next_pass != null and px > 0.8 and px < 3.0 and absf(px2 - px * 2.0) < 0.05, "px=%.2f at 0.03, %.2f at 0.06 (1920 px screen)" % [px, px2])
	var shape := (player.get_node("Shape") as CollisionShape3D)
	var cyl := shape.shape as CylinderShape3D
	var top := shape.position.y + cyl.height * 0.5
	check("collision matches HINGE's 1.73 m", absf(top - 1.73) < 0.03 and shape.position.y - cyl.height * 0.5 >= 0.04, "bottom=%.2f top=%.2f" % [shape.position.y - cyl.height * 0.5, top])


## Free spots for the player (a cylinder of the player's radius) on a grid, plus flood fill from spawn.
func _free_grid(step: float) -> Dictionary:
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CylinderShape3D.new()
	s.radius = R
	s.height = 1.4
	q.shape = s
	q.exclude = [player.get_rid()]
	q.collide_with_bodies = true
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
				if not (c is RigidBody3D) and not (c as Node).name == "Walls" and not (c as Node).is_in_group("enemy"):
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
	# Central combat area (the middle 60 % of the yard) is almost all open.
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
	# Step 1 polish: two islands and a few clusters set in from the fences break up the middle, so.
	# The centre is no longer empty; the yard stays at least 65 % open.
	check("yard is mostly open ground (combat space)", open > 0.65 and centre > 0.82, "open=%.0f%% centre=%.0f%%" % [open * 100.0, centre * 100.0])
	# Every free spot is reachable from spawn (no sealed pockets).
	var start := Vector2i(roundi((chapter.spawn.x + float(g["hx"])) / 0.5), roundi((chapter.spawn.z + float(g["hz"])) / 0.5))
	var seen := {start: true}
	var todo: Array[Vector2i] = [start]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Vector2i = c + d
			if free.get(nb, false) and not seen.has(nb):
				seen[nb] = true
				todo.append(nb)
	check("every open spot is reachable from spawn", seen.size() >= n_free - 2, "reached=%d free=%d" % [seen.size(), n_free])
	# No dead-end notches: a free spot with walls/props on 3 sides within 1 m is a pocket (a lane.
	# 3 m wide between prop surfaces leaves 3 - 2 x 0.38 = 2.24 m for the player's centre).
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
				where += " (%.1f, %.1f)" % [-float(g["hx"]) + (k as Vector2i).x * 0.5, -float(g["hz"]) + (k as Vector2i).y * 0.5]
	check("no pockets narrower than 3 m to get wedged in", pockets == 0, "pockets=%d %s" % [pockets, where])
	_test_lanes()


## Every open spot away from the fence line sits in a lane at least about 3 m wide (LaneCheck: a 2 m.
## Block of free centre positions = 2.76 m between surfaces). The fence line itself is covered by the.
## Pocket test above.
func _test_lanes() -> void:
	var st := 0.25
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CylinderShape3D.new()
	s.radius = R
	s.height = 1.4
	q.shape = s
	q.exclude = [player.get_rid()]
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
				if not (c is RigidBody3D) and (c as Node).name != "Walls" and not (c as Node).is_in_group("enemy"):
					ok = 0
			f[j * nx + i] = ok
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
	check("lanes between junk are at least about 3 m wide", inner == 0, "narrow spots=%d %s" % [inner, where])


func _test_shadows_stable() -> void:
	var sun := chapter.sun
	var d0 := sun.directional_shadow_max_distance
	player.teleport(Vector3(0, 0, -9))
	await steps(20)
	var d1 := sun.directional_shadow_max_distance
	player.teleport(chapter.spawn)
	await steps(5)
	var panel: DebugPanel = main.get("panel")
	var soft := panel.sliders["shadow_soft"] as FSlider
	var before := sun.shadow_blur
	soft.set_from_ratio(0.75)
	var live := sun.shadow_blur
	panel.set_outline(false)
	panel.set_outline(true)
	check("SHADOW SOFT slider sets the blur live (and survives OUTLINE ON/OFF)", absf(live - 4.5) < 0.06 and absf(sun.shadow_blur - 4.5) < 0.06 and panel.copy_values_text().contains("shadow=4.5"), "theme=%.1f live=%.1f after toggle=%.1f" % [before, live, sun.shadow_blur])
	soft.set_from_ratio(before / 6.0)
	var th := JunkTheme.get_default()
	var sh := panel.sliders["sun_height"] as FSlider
	var el0 := th.sun_elevation
	var fwd := -sun.global_transform.basis.z
	var meas := rad_to_deg(asin(-fwd.y))
	sh.set_from_ratio((40.0 - 15.0) / 74.0)
	var fwd2 := -sun.global_transform.basis.z
	var meas2 := rad_to_deg(asin(-fwd2.y))
	sh.set_from_ratio((el0 - 15.0) / 74.0)
	check("sun is high (short shadows) and SUN HEIGHT moves it live", el0 >= 55.0 and absf(meas - el0) < 0.5 and absf(meas2 - 40.0) < 0.6 and panel.copy_values_text().contains("sun=%d" % roundi(el0)), "theme=%.0f sun=%.1f slider40=%.1f" % [el0, meas, meas2])
	check("shadows are soft and light (theme values applied)", sun.shadow_opacity < 0.9 and absf(sun.shadow_opacity - th.shadow_opacity) < 0.001 and sun.shadow_blur >= 2.0, "opacity=%.2f blur=%.1f" % [sun.shadow_opacity, sun.shadow_blur])
	check("shadows: fixed range, no distance fade (same darkness everywhere)", absf(d0 - d1) < 0.001 and sun.directional_shadow_fade_start >= 0.999 and d0 >= 35.0, "range=%.1f fade_start=%.2f" % [d0, sun.directional_shadow_fade_start])
