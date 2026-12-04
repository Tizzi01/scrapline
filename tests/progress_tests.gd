extends Node
# tests for the progression: xp per kill, levels, the hud bits
# run: open tests/progress_tests.tscn and press f6, or the 4.7.2 exe with this scene
# saving is turned off before the game loads, so the real save file is never touched

var passed := 0
var failed := 0
var main: Node
var player: Player
var spawner: DummySpawner
var progress: Progress


func _ready() -> void:
	Progress.save_enabled = false
	Player.ensure_actions()
	main = load("res://scenes/main.tscn").instantiate()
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

	progress = main.get_node_or_null("Progress") as Progress

	_test_node_is_there()
	_test_fresh_start()
	await _test_kill_gives_xp()
	await _test_level_up()
	_test_levels_get_longer()
	_test_hud_bits()
	await _test_level_up_heals()
	check("progress: the menu caption stays quiet while saving is off", Progress.peek_caption() == "")

	print("PROGRESS: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func check(label: String, ok: bool, detail := "") -> void:
	if ok:
		passed += 1
		print("PASS  %s" % label)
	else:
		failed += 1
		print("FAIL  %s  %s" % [label, detail])


func _test_node_is_there() -> void:
	check("progress: main has a Progress node", progress != null)


func _test_fresh_start() -> void:
	check("progress: starts at level 1 with no xp", progress.level == 1 and progress.xp == 0,
		"level %d xp %d" % [progress.level, progress.xp])
	check("progress: first level needs 40 xp", progress.xp_to_next() == 40, str(progress.xp_to_next()))


# a walker cut down is worth xp
func _test_kill_gives_xp() -> void:
	var w := spawner.spawn_walker(player.global_position)
	await get_tree().physics_frame
	var before := progress.xp
	w.apply_cut(["torso"], Vector3.UP, 0.6)
	for i in 5:
		await get_tree().physics_frame
	check("progress: a kill gives xp", progress.xp == before + progress.xp_per_kill,
		"xp %d" % progress.xp)
	check("progress: kills are counted", progress.kills == 1, str(progress.kills))


# enough xp rolls the level over, leftover carries
func _test_level_up() -> void:
	var seen := [0]
	progress.leveled.connect(func(l: int) -> void: seen[0] = l)
	progress.add_xp(35)
	await get_tree().process_frame
	check("progress: reaches level 2", progress.level == 2, str(progress.level))
	check("progress: the leftover carries over", progress.xp == 5, str(progress.xp))
	check("progress: level up signal", seen[0] == 2, str(seen[0]))
	check("progress: total xp keeps everything", progress.total_xp == 45, str(progress.total_xp))


func _test_levels_get_longer() -> void:
	check("progress: level 2 needs more than level 1", progress.xp_to_next() == 60, str(progress.xp_to_next()))


func _test_hud_bits() -> void:
	var lbl := main.get_node_or_null("HUD/Combat/Level") as Label
	check("progress: the hud shows the level", lbl != null and lbl.text.begins_with("LV 2"), lbl.text if lbl != null else "none")
	var bar := main.get_node_or_null("HUD/Combat/LevelBar") as ColorRect
	check("progress: the bar fills a little", bar != null and bar.size.x > 0.0 and bar.size.x < 160.0,
		str(bar.size.x) if bar != null else "none")
	var banner := main.get_node_or_null("HUD/Combat/LevelBanner") as Label
	check("progress: the level up banner showed", banner != null and banner.text == "LEVEL 2" and banner.modulate.a > 0.0,
		banner.text if banner != null else "none")


# the hearts come back on a level up
func _test_level_up_heals() -> void:
	var health := player.get_node_or_null("HingeHealth") as HingeHealth
	if health == null:
		# the attack director skips the hearts inside tests, add them the way the foundry tests do
		health = HingeHealth.new()
		health.name = "HingeHealth"
		health.settings = load("res://settings/attack.tres") as AttackSettings
		player.add_child(health)
		await get_tree().physics_frame
	health.hp = 2
	progress.add_xp(progress.xp_to_next())
	await get_tree().process_frame
	check("progress: a level up heals hinge", health.hp == health.settings.max_hp, "hp %d" % health.hp)
