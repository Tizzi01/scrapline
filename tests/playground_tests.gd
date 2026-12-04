extends Node
# tests for the playground in main4: the blank arena and the admin bar
# run: open tests/playground_tests.tscn and press f6, or the 4.7.2 exe with this scene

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

	# wait for boot (90 s max)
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

	# never touch the real save files from a test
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
	await _test_hook()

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
	check("playground: every power is there", powers.get_children().filter(func(c): return c is Power).size() == 10)


func _test_bar_is_there() -> void:
	check("admin: the bar is built", admin != null and admin.bar != null)
	if admin == null:
		return
	check("admin: fourteen buttons", admin.buttons.size() == 14, str(admin.buttons.size()))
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
	check("admin: it lands a few steps from hinge", d > 2.0 and d < 7.0, "%.2f away" % d)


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


# heal fills the hearts, respawn also puts hinge back on his spawn spot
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
	check("admin: respawn puts hinge back on the spawn", d < 0.5, "%.2f away" % d)
	check("admin: respawn fills the hearts too", health.hp == health.settings.max_hp, "hp %d" % health.hp)


# hurt takes one heart, so the flash and the hearts can be tried without a robot
func _test_hurt() -> void:
	var health := player.get_node("HingeHealth") as HingeHealth
	health.hp = health.settings.max_hp
	admin.press("hurt")
	await get_tree().physics_frame
	check("admin: hurt takes one heart", health.hp == health.settings.max_hp - 1, "hp %d" % health.hp)
	for i in 15:
		await get_tree().physics_frame
	admin.press("heal")


# the hook switch hangs a crane hook over the arena, it swings and throws hinge and robots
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

	# hinge under the hook gets thrown along the swing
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
	check("hook: it catches hinge", caught[0] > 0)
	check("hook: hinge is thrown off the spot", d > 1.0, "moved %.2f" % d)
	check("hook: a plain hook costs no heart", health.hp == health.settings.max_hp, "hp %d" % health.hp)
	player.teleport(main.get_node("Junkyard").spawn)

	# a robot under it gets caught too
	var before: int = caught[0]
	var w := spawner.spawn_walker(start + Vector3(0, 0, 4.0))
	w.walking = false   # stand still under the hook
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


# the yard starts quiet: no wave timer running until the bar turns it on
func _test_waves_start_off() -> void:
	check("admin: waves start off", not admin.waves_on)
	admin.press("waves")
	check("admin: waves switch turns them on", admin.waves_on)
	admin.press("waves")
	check("admin: waves off again", not admin.waves_on)
	await get_tree().physics_frame
