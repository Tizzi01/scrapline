extends Node
# tests for the playground in main4: the blank arena and the admin bar

var passed := 0
var failed := 0
var main: Node
var player: Player
var spawner: DummySpawner
var powers: PowerBar
var admin: AdminPanel


func _ready() -> void:
	Player.ensure_actions()
	main = load("res://scenes/main4.tscn").instantiate()
	add_child(main)
	player = main.get_node("Player")
	spawner = main.get_node("Dummies")

	var t0 := Time.get_ticks_msec()
	while main.get("boot_done") != true:
		await get_tree().process_frame
		if Time.get_ticks_msec() - t0 > 90000:
			print("FAIL boot never finished")
			get_tree().quit(1)
			return
	for i in 10:
		await get_tree().physics_frame

	powers = main.get_node("Powers") as PowerBar
	admin = powers.get_node_or_null("AdminPanel") as AdminPanel

	# never touch the real save from a test
	var tuning := powers.get_node_or_null("PowerTuning") as PowerTuning
	if tuning != null:
		tuning.keep_layout = false
	var combos := powers.get_node_or_null("ComboSystem") as ComboSystem
	if combos != null:
		combos.keep_found = false

	_test_level_is_playground()
	_test_bar_is_there()
	await _test_spawn_one()
	await _test_spawn_four()
	await _test_clear()
	_test_switches()
	await _test_waves_start_off()
	await _test_heal_and_respawn()
	await _test_hurt()
	await _test_sounds()
	await _test_light()
	await _test_die()
	await _test_grid_and_floor()
	await _test_free_cam()
	await _test_hook()
	await _test_new_powers()
	await _test_blade_voice()
	await _test_blink()
	await _test_gravity()
	await _test_charger()
	await _test_boss()

	print("PLAYGROUND: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func check(label: String, ok: bool, detail := "") -> void:
	if ok:
		passed += 1
		print("PASS  %s" % label)
	else:
		failed += 1
		print("FAIL  %s  %s" % [label, detail])


func _test_level_is_playground() -> void:
	var level := main.get_node("Junkyard")
	check("playground: main4 loads the playground scene",
		level.scene_file_path == "res://scenes/chapters/playground.tscn", level.scene_file_path)
	check("playground: it has a floor", level.get_node_or_null("FloorMesh") != null)
	check("playground: no junk in the way", level.get_node("Props").get_child_count() == 0)
	check("playground: every power is there", powers.get_children().filter(func(c): return c is Power).size() == 15)


func _test_bar_is_there() -> void:
	check("admin: the bar is built", admin != null and admin.bar != null)
	if admin == null:
		return
	check("admin: twenty two buttons", admin.buttons.size() == 22, str(admin.buttons.size()))
	var hud_layer := main.get_node_or_null("HUD/Controls")
	check("admin: the bar lives in the hud", hud_layer != null and admin.bar.get_parent() == hud_layer)
	var stick := main.get_node_or_null("HUD/Controls/Stick")
	check("admin: taps on the bar never grab the stick", stick != null and (stick.get("blockers") as Array).has(admin.bar))
	var r := admin.bar.get_global_rect()
	check("admin: the bar sits across the top middle", r.size.x >= 600.0 and r.position.x > 100.0 and r.position.y < 120.0 and admin.bar.visible,
		"rect %s visible %s" % [str(r), str(admin.bar.visible)])


func _test_spawn_one() -> void:
	var before := spawner.walkers.size()
	admin.press("spawn")
	await get_tree().physics_frame
	check("admin: spawn 1 adds a robot", spawner.walkers.size() == before + 1, str(spawner.walkers.size()))
	var w := spawner.walkers[spawner.walkers.size() - 1]
	var d := Vector2(w.global_position.x - player.global_position.x, w.global_position.z - player.global_position.z).length()
	check("admin: it lands a few steps from the player", d > 2.0 and d < 7.0, "%.2f away" % d)


func _test_spawn_four() -> void:
	var before := spawner.walkers.size()
	admin.press("spawn4")
	await get_tree().physics_frame
	check("admin: spawn 4 adds four robots", spawner.walkers.size() == before + 4, str(spawner.walkers.size() - before))


func _test_clear() -> void:
	admin.press("clear")
	for i in 30:
		await get_tree().physics_frame
	check("admin: clear takes every robot apart", spawner.all().is_empty(), str(spawner.all().size()))


func _test_switches() -> void:
	var tools := powers.get_node("SandboxTools") as SandboxTools

	admin.press("god")
	check("admin: god switch turns god mode on", tools.god and admin.is_on("god"))
	admin.press("god")
	check("admin: god switch turns it off again", not tools.god)

	admin.press("free")
	check("admin: free cooldowns switch", Power.free_cooldowns and admin.buttons["free"].text.ends_with("ON"))
	admin.press("free")
	check("admin: free cooldowns off again", not Power.free_cooldowns and not admin.buttons["free"].text.ends_with("ON"))

	admin.press("hold")
	check("admin: hold switch", tools.hold)
	admin.press("hold")
	check("admin: hold off again", not tools.hold)

	admin.press("slow")
	check("admin: slow motion switch", tools.slow)
	admin.press("slow")
	check("admin: slow motion off again", not tools.slow)


func _test_heal_and_respawn() -> void:
	var health := player.get_node_or_null("HingeHealth") as HingeHealth
	if health == null:
		health = HingeHealth.new()
		health.name = "HingeHealth"
		health.settings = load("res://settings/attack.tres") as AttackSettings
		player.add_child(health)
		await get_tree().physics_frame
	health.hp = 1
	admin.press("heal")
	check("admin: heal fills the hearts", health.hp == health.settings.max_hp, "hp %d" % health.hp)

	health.hp = 2
	player.global_position = Vector3(5, 0, -5)
	admin.press("home")
	await get_tree().physics_frame
	var spawn: Vector3 = main.get_node("Junkyard").spawn
	var d := player.global_position.distance_to(spawn)
	check("admin: respawn puts the player back on the spawn", d < 0.5, "%.2f away" % d)
	check("admin: respawn fills the hearts too", health.hp == health.settings.max_hp, "hp %d" % health.hp)


func _test_hurt() -> void:
	var health := player.get_node("HingeHealth") as HingeHealth
	health.hp = health.settings.max_hp
	admin.press("hurt")
	await get_tree().physics_frame
	check("admin: hurt takes one heart", health.hp == health.settings.max_hp - 1, "hp %d" % health.hp)
	for i in 15:
		await get_tree().physics_frame
	admin.press("heal")


func _test_sounds() -> void:
	Sfx.enabled = true
	Sfx.everything = true
	var missing := []
	for n in Sfx.GAIN:
		if Sfx.stream(n) == null:
			missing.append(n)
	check("sfx: every sound in the mix has a file", missing.is_empty(), str(missing))
	for n in Sfx.GAIN:
		check("sfx: %s stays under +3 db so a peak never clips" % n, float(Sfx.GAIN[n]) <= 3.0)
	var health := player.get_node("HingeHealth") as HingeHealth
	var before := health.get_children().filter(func(c): return c is AudioStreamPlayer).size()
	health.hp = health.settings.max_hp
	health.invuln = 0.0
	health.take_hit(1, Vector3(0, 0, 1))
	var after := health.get_children().filter(func(c): return c is AudioStreamPlayer).size()
	check("sfx: a hit on the player plays the hurt sound", after == before + 1, "%d -> %d" % [before, after])
	health.hp = health.settings.max_hp

	var bus := AudioServer.get_bus_index("SFX")
	check("sfx: the hit went through the SFX bus", bus != -1
		and AudioServer.get_bus_effect_count(bus) > 0 and AudioServer.get_bus_effect(bus, 0) is AudioEffectCompressor)
	var master := AudioServer.get_bus_index("Master")
	var limited := false
	for e in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, e) is AudioEffectHardLimiter:
			limited = true
	check("sfx: master has a hard limiter", limited)

	var vs := Sfx.variants("cut")
	check("sfx: cut has more than one variant", vs.size() >= 2, str(vs.size()))
	var repeats := 0
	var last_stream: AudioStream = null
	for i in 12:
		Sfx.play(self, "cut")
		var p := get_children().filter(func(c): return c is AudioStreamPlayer).back() as AudioStreamPlayer
		if p.stream == last_stream:
			repeats += 1
		last_stream = p.stream
	check("sfx: round robin never repeats a variant back to back", repeats == 0, "%d repeats" % repeats)

	for i in 10:
		Sfx.play(self, "kill")
	check("sfx: a burst of kills is capped", Sfx.live_count("kill") <= Sfx.VOICES["kill"], str(Sfx.live_count("kill")))
	check("sfx: the sound tour lists every mix name", admin.SOUND_TOUR.size() == Sfx.GAIN.size())
	for n in Sfx.LIVE:
		check("sfx: approved sound %s is in the mix" % n, Sfx.GAIN.has(n) and Sfx.stream(n) != null)

	Sfx.everything = false
	var quiet_before := get_children().filter(func(c): return c is AudioStreamPlayer).size()
	Sfx.play(self, "kill")
	var quiet_after := get_children().filter(func(c): return c is AudioStreamPlayer).size()
	check("sfx: an unapproved sound stays silent", quiet_after == quiet_before)
	Sfx.play(self, "footstep")
	check("sfx: an approved sound plays", get_children().filter(func(c): return c is AudioStreamPlayer).size() == quiet_before + 1)

	# step players free themselves after 0.2 s, count them frame by frame
	Input.action_press("move_right")
	var walked := await _count_steps(60)
	Input.action_release("move_right")
	check("sfx: walking plays footsteps", walked >= 2 and walked <= 7, "%d steps in a second" % walked)
	for i in 40:
		await get_tree().physics_frame
	var standing := await _count_steps(30)
	check("sfx: standing still plays none", standing == 0, str(standing))
	Sfx.everything = true


func _count_steps(frames: int) -> int:
	var seen := {}
	for i in frames:
		await get_tree().physics_frame
		for c in player.get_children():
			if c is AudioStreamPlayer3D and Sfx.variants("footstep").has(c.stream):
				seen[c.get_instance_id()] = true
	return seen.size()


func _test_light() -> void:
	var chapter := main.get_node("Junkyard") as JunkyardChapter
	var env: Environment = chapter.world_env.environment
	var ambient_before := env.ambient_light_energy
	admin.press("light")
	await get_tree().process_frame
	var lamp := chapter.get_node_or_null("AdminLight") as SpotLight3D
	check("light: the switch hangs a lamp over the arena", lamp != null and admin.is_on("light"))
	check("light: the lamp throws shadows", lamp != null and lamp.shadow_enabled)
	check("light: the lamp is high up pointing down", lamp != null and lamp.global_position.y > 8.0
		and lamp.global_transform.basis.z.y > 0.5)
	check("light: the flat ambient is turned down so shadows read", env.ambient_light_energy < ambient_before,
		"%.2f -> %.2f" % [ambient_before, env.ambient_light_energy])
	admin.press("light")
	await get_tree().process_frame
	check("light: off again puts the ambient back", chapter.get_node_or_null("AdminLight") == null
		and is_equal_approx(env.ambient_light_energy, ambient_before) and not admin.is_on("light"))


func _test_grid_and_floor() -> void:
	var chapter := main.get_node("Junkyard") as JunkyardChapter
	var floor_mesh := chapter.get_node("FloorMesh") as MeshInstance3D
	var env: Environment = chapter.world_env.environment

	admin.press("grid")
	await get_tree().process_frame
	var mat := floor_mesh.material_override as ShaderMaterial
	check("grid: the switch puts the grid shader on the floor", mat != null and mat.shader != null and admin.is_on("grid"))
	check("grid: a line every metre, a heavy one every five", mat != null
		and is_equal_approx(float(mat.get_shader_parameter("cell")), 1.0)
		and is_equal_approx(float(mat.get_shader_parameter("big_every")), 5.0))

	var sky0 := env.background_color
	admin.press("floor")
	await get_tree().process_frame
	var floor_mat := floor_mesh.mesh.surface_get_material(0) as StandardMaterial3D
	check("floor: one press goes grey", floor_mat != null and floor_mat.albedo_color.r < 0.7 and floor_mat.albedo_color.r > 0.4,
		str(floor_mat.albedo_color) if floor_mat != null else "none")
	check("floor: the sky follows the floor", env.background_color != sky0)
	check("floor: the grid takes the new floor colour", mat != null
		and (mat.get_shader_parameter("base") as Color).r < 0.7)
	admin.press("floor")
	await get_tree().process_frame
	check("floor: two presses go dark", floor_mat.albedo_color.r < 0.25, str(floor_mat.albedo_color))
	admin.press("floor")
	await get_tree().process_frame
	check("floor: three presses are back to white", floor_mat.albedo_color.r > 0.9 and env.background_color == sky0)

	admin.press("grid")
	await get_tree().process_frame
	check("grid: off again clears the floor", floor_mesh.material_override == null and not admin.is_on("grid"))


func _test_free_cam() -> void:
	var rig := main.get_node("CamRig") as CamRig
	var stick := main.get_node("HUD/Controls/Stick") as FloatStick
	var cam := rig.cam
	await get_tree().process_frame
	var home := cam.global_position

	admin.press("cam")
	await get_tree().process_frame
	var fc: Node = admin.get_node_or_null("FreeCam")
	check("cam: the switch unlocks the camera", fc != null and admin.is_on("cam") and not rig.is_processing())
	check("cam: the stick stays on, the left hand still plays", stick.enabled)
	if fc == null:
		return
	var d0: float = cam.global_position.distance_to(fc.focus())

	fc.orbit(Vector2(400, 0))
	await get_tree().process_frame
	var p1 := cam.global_position
	check("cam: a drag orbits around the player", p1.distance_to(home) > 1.0
		and absf(cam.global_position.distance_to(fc.focus()) - d0) < 0.05, str(p1))
	var fwd := -cam.global_transform.basis.z
	var to_focus: Vector3 = (fc.focus() - cam.global_position).normalized()
	check("cam: it keeps looking at the player", fwd.dot(to_focus) > 0.99)

	fc.zoom(0.5)
	await get_tree().process_frame
	check("cam: a pinch zooms in", cam.global_position.distance_to(fc.focus()) < d0 * 0.6)
	fc.zoom(100.0)
	await get_tree().process_frame
	check("cam: the zoom has a far limit", cam.global_position.distance_to(fc.focus()) <= float(fc.DIST_MAX) + 0.1)

	admin.press("cam")
	await get_tree().process_frame
	await get_tree().process_frame
	check("cam: off snaps the camera back", cam.global_position.distance_to(home) < 0.5 and rig.is_processing()
		and admin.get_node_or_null("FreeCam") == null, str(cam.global_position))
	check("cam: the stick is still on after", stick.enabled)


func _test_die() -> void:
	var health := player.get_node("HingeHealth") as HingeHealth
	var lives: Node = powers.get_children().filter(func(c): return c.has_method("lives_left"))[0]
	check("lives: the power is in the playground", lives != null and lives.lives_left() == 3, str(lives.lives_left()))
	Sfx.everything = true
	health.hp = health.settings.max_hp
	admin.press("die")
	await get_tree().physics_frame
	check("lives: a spare life puts the player straight back up", health.alive and health.hp == health.settings.max_hp
		and lives.lives_left() == 2, "alive %s hp %d lives %d" % [str(health.alive), health.hp, lives.lives_left()])
	var came_back := lives.get_children().filter(func(c): return c is AudioStreamPlayer).size()
	check("lives: the come back sound plays", came_back == 1, str(came_back))
	for i in 20:
		await get_tree().physics_frame

	lives._lives_left = 0
	health.hp = health.settings.max_hp
	var fell := player.global_position
	admin.press("die")
	await get_tree().physics_frame
	check("admin: die takes every heart", health.hp == 0 and not health.alive, "hp %d alive %s" % [health.hp, str(health.alive)])
	var t0 := Time.get_ticks_msec()
	while not health.alive and Time.get_ticks_msec() - t0 < 6000:
		await get_tree().process_frame
	check("admin: the player comes back after dying", health.alive and health.hp == health.settings.max_hp,
		"hp %d alive %s" % [health.hp, str(health.alive)])
	var moved := Vector2(player.global_position.x - fell.x, player.global_position.z - fell.z).length()
	check("death: he comes back somewhere else, not where he fell", moved > 3.0, "%.1f m away" % moved)
	# rings come a beat apart, give them a few frames
	for i in 6:
		await get_tree().physics_frame
	# the health node has no owner, its rings land in the current scene
	check("death: rings burst out of him",
		get_tree().current_scene.find_children("*BurstRing*", "MeshInstance3D", true, false).size() >= 1)
	for i in 44:
		await get_tree().physics_frame
	check("death: he is solid again after the flicker", player.pivot.visible)


func _test_hook() -> void:
	var props := main.get_node("Junkyard/Props") as Node3D
	admin.press("hook")
	await get_tree().physics_frame
	var hook := props.get_node_or_null("CraneHook") as CraneHook
	check("hook: the switch hangs a crane hook in the arena", hook != null and admin.is_on("hook"))
	if hook == null:
		return
	check("hook: the frame is baked into the yard look", hook.body != null and hook.mesh_instance != null
		and hook.mesh_instance.mesh != null and hook.mesh_instance.mesh.get_surface_count() > 0)
	check("hook: the modelled csg is hidden after the bake",
		not (hook.get_node("Beam") as Node3D).visible and not (hook.get_node("PostA") as Node3D).visible)
	check("hook: the arm keeps its own dark steel",
		(hook.get_node("Arm/Cable") as CSGShape3D).material != null and (hook.get_node("Arm/Hook") as Node3D).visible)

	var arm := hook.get_node("Arm") as Node3D
	var r0 := arm.rotation.z
	var swung := false
	for i in 40:
		await get_tree().physics_frame
		if absf(arm.rotation.z - r0) > 0.05:
			swung = true
			break
	check("hook: the arm swings", swung)

	var health := player.get_node("HingeHealth") as HingeHealth
	health.hp = health.settings.max_hp
	var caught := [0]
	hook.caught.connect(func(_b: Node3D) -> void: caught[0] += 1)
	var start := hook.global_position
	player.teleport(start)
	for i in 240:
		await get_tree().physics_frame
		if caught[0] > 0:
			break
	for i in 12:
		await get_tree().physics_frame
	var d := Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
	check("hook: it catches the player", caught[0] > 0)
	check("hook: the player is thrown off the spot", d > 1.0, "moved %.2f" % d)
	check("hook: a plain hook costs no heart", health.hp == health.settings.max_hp, "hp %d" % health.hp)
	player.teleport(main.get_node("Junkyard").spawn)

	var before: int = caught[0]
	var w := spawner.spawn_walker(start + Vector3(0, 0, 4.0))
	w.walking = false
	for i in 240:
		await get_tree().physics_frame
		if caught[0] > before:
			break
	check("hook: it catches a robot", caught[0] > before)
	if is_instance_valid(w):
		w.apply_cut(["torso"], Vector3.UP, 0.6)
	for i in 10:
		await get_tree().physics_frame

	admin.press("hook")
	await get_tree().physics_frame
	check("hook: the switch takes it away again",
		props.get_node_or_null("CraneHook") == null and not admin.is_on("hook"))


func _test_waves_start_off() -> void:
	check("admin: waves start off", not admin.waves_on)
	admin.press("waves")
	check("admin: waves switch turns them on", admin.waves_on)
	admin.press("waves")
	check("admin: waves off again", not admin.waves_on)
	await get_tree().physics_frame

func _test_new_powers() -> void:
	var slasher := main.get_node("Slash") as Slasher
	var wind: Node = powers.get_node("Windcut")
	var spells: Node = powers.get_node("DrawSpells")
	var line := PackedVector3Array([Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3(0, 0, -1)])
	check("windcut: a straight line is a needle", WindcutPower.classify(line, 2.0) == "needle")
	var arc := PackedVector3Array()
	for i in 12:
		arc.append(Vector3(sin(i * 0.15) * 1.5, 0, -cos(i * 0.15) * 1.5))
	check("windcut: a curve is a wave", WindcutPower.classify(arc, 2.5) == "wave")
	var loop := PackedVector3Array()
	for i in 40:
		loop.append(Vector3(sin(i * 0.4) * 0.6, 0, -1.0 - cos(i * 0.4) * 0.6))
	check("windcut: a loop is a scribble", WindcutPower.classify(loop, 9.6) == "scribble")
	wind.use(powers._ctx)
	check("windcut: on, the full line stays drawable", wind.is_on() and absf(slasher.max_rot() - slasher.settings.max_rotation()) < 0.01)
	spawner.spawn_walker(player.global_position)
	var cuts := slasher.cuts
	WindBlade.needle(slasher, player.global_position + Vector3.UP * 0.95, Vector3.FORWARD)
	for i in 30:
		await get_tree().physics_frame
	check("windcut: the needle cuts the robot in its path", slasher.cuts > cuts, str(slasher.cuts - cuts))
	var wv := WindBlade.wave(slasher, player.global_position + Vector3.UP * 0.95, Vector3.FORWARD)
	wv.path = PackedVector3Array([player.global_position + Vector3(0, 0.95, -2), player.global_position + Vector3(3, 0.95, -2)])
	for i in 30:
		await get_tree().physics_frame
	check("windcut: the wave bends along the drawn line", wv.dir.x > 0.9, str(wv.dir) + " at " + str(wv.global_position))
	wind._ends_at = 0.0
	wind._end()   # or every swing after this throws wind
	var star := PackedVector3Array()
	for k in 5:
		var a := deg_to_rad(90.0 + 144.0 * k)
		var b := deg_to_rad(90.0 + 144.0 * (k + 1))
		for s in 20:
			star.append(Vector3(cos(a), 0, -sin(a)).lerp(Vector3(cos(b), 0, -sin(b)), s / 20.0) * 2.0)
	check("spells: a star drawn in one line is a star", DrawSpellsPower.is_star(star, 19.0))
	check("spells: a curve is not a star", not DrawSpellsPower.is_star(arc, 2.4))
	spawner.spawn_walker(player.global_position + Vector3(2, 0, 4))
	spells.use(powers._ctx)
	spells.cast(player.global_position)
	for i in 60:
		await get_tree().physics_frame
	var slowed := spawner.all().filter(func(d): return d.slow_k < 1.0).size()
	check("spells: a robot inside the circle crawls", slowed >= 1, str(slowed))
	spells.field.finish()
	await get_tree().physics_frame
	slowed = spawner.all().filter(func(d): return d.slow_k < 1.0).size()
	check("spells: the circle gone, it walks again", slowed == 0, str(slowed))
	admin.press("clear")


func _test_blade_voice() -> void:
	var slasher := main.get_node("Slash") as Slasher
	var cam := get_viewport().get_camera_3d()
	admin.press("clear")
	slasher.set_mode(0)
	slasher.set_style(0)
	var h := player.global_position
	var a := cam.unproject_position(h + Vector3(-1.5, 0, 0.5))
	var b := cam.unproject_position(h + Vector3(1.5, 0, 0.5))
	for n in 2:
		slasher.press(a)
		for i in 8:
			slasher.drag(a.lerp(b, (i + 1) / 8.0))
			await get_tree().physics_frame
		slasher.release(b)
		var quiet := true
		var heard := false
		for i in 60:
			await get_tree().physics_frame
			if slasher.state == Slasher.SWING and slasher.phase == Slasher.WIND and slasher._voice != null:
				quiet = false
			if slasher._voice != null and slasher._voice.playing:
				heard = true
		check("voice: swing %d is silent in the wind up" % (n + 1), quiet)
		check("voice: swing %d sings" % (n + 1), heard)
		for i in 40:
			await get_tree().physics_frame
		check("voice: swing %d goes quiet after" % (n + 1), slasher._voice == null)


func _test_blink() -> void:
	var blink := powers.get_node("Blink") as BlinkPower
	var from := player.global_position
	blink._target = from + Vector3(3, 0, 0)
	blink.use(powers._ctx)
	await get_tree().physics_frame
	check("blink: the player is where the click was", player.global_position.distance_to(from + Vector3(3, 0, 0)) < 0.5)
	check("blink: it cools down after", not blink.can_use())


func _test_boss() -> void:
	admin.press("boss")
	await get_tree().physics_frame
	var boss := main.get_node_or_null("JunkBoss") as JunkBoss
	check("boss: the button spawns one", boss != null)
	if boss == null: return
	var c := boss.centre("ArmL")
	var w0 := Wallet.balance()
	boss.blade_capsule(c + Vector2(-2, 0), c + Vector2(2, 0), 0.3, Vector3.BACK, 5.0)
	check("boss: a cut arm falls apart", not boss.limbs["ArmL"]["on"])
	check("boss: a limb pays scrap", Wallet.balance() >= w0 + 3, str(Wallet.balance() - w0))
	check("boss: every bit is loose on the floor", boss._loose["ArmL"].size() == boss.limbs["ArmL"]["bits"].size())
	var h := boss.centre("Head")
	boss.blade_capsule(h + Vector2(-2, 0), h + Vector2(2, 0), 0.3, Vector3.BACK, 5.0)
	check("boss: the head stays on while an arm is up", boss.alive and boss.limbs["Head"]["on"])
	boss._regrow["ArmL"] = 0.0
	await get_tree().create_timer(boss.pull_time + 1.5).timeout
	check("boss: the scrap pulls back into an arm", boss.limbs["ArmL"]["on"])
	for n in ["ArmL", "ArmR"]:
		var a := boss.centre(n)
		boss.blade_capsule(a + Vector2(-2, 0), a + Vector2(2, 0), 0.3, Vector3.BACK, 5.0)
	h = boss.centre("Head")
	boss.blade_capsule(h + Vector2(-2, 0), h + Vector2(2, 0), 0.3, Vector3.BACK, 5.0)
	check("boss: no arms, the head goes and he dies", not boss.alive)


func _test_gravity() -> void:
	admin.press("clear")
	var d := spawner.spawn_walker(player.global_position + Vector3(2, 0, 2))
	var g: Node = powers.get_node("Gravity")
	g._cd = 0.0
	g.use(powers._ctx)
	for i in 12:
		await get_tree().physics_frame
	check("gravity: a robot next to you gets pinned down", d.model.scale.y < 0.75 and d.process_mode == Node.PROCESS_MODE_DISABLED, str(d.model.scale.y))
	g._release()
	for i in 30:
		await get_tree().physics_frame
	check("gravity: it gets up after", d.model.scale.y > 0.9 and d.process_mode == Node.PROCESS_MODE_INHERIT, str(d.model.scale.y))
	admin.press("clear")


func _test_charger() -> void:
	admin.press("clear")
	var c := spawner.spawn_walker(player.global_position + Vector3(0, 0, 3), 1)
	check("charger: the level 3 bot is its own kind", c is ChargerBot)
	var near := 99.0
	for i in 240:
		await get_tree().physics_frame
		near = minf(near, c.global_position.distance_to(player.global_position))
	check("charger: it winds up and rams the player", near < 1.2, str(near))
	admin.press("clear")
