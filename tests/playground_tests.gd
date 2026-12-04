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
	check("admin: ten buttons", admin.buttons.size() == 10, str(admin.buttons.size()))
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


# the yard starts quiet: no wave timer running until the bar turns it on
func _test_waves_start_off() -> void:
	check("admin: waves start off", not admin.waves_on)
	admin.press("waves")
	check("admin: waves switch turns them on", admin.waves_on)
	admin.press("waves")
	check("admin: waves off again", not admin.waves_on)
	await get_tree().physics_frame
