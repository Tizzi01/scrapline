extends Node
# tests for the progression: xp per kill, levels, the hud bits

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
	await _test_scrap()
	await _test_lobby()
	await _test_level()
	_test_fists()
	await _test_shop()
	await _test_pages()
	await _test_gun()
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


func _test_level_up_heals() -> void:
	var health := player.get_node_or_null("HingeHealth") as HingeHealth
	if health == null:
		# attack director skips the hearts in tests
		health = HingeHealth.new()
		health.name = "HingeHealth"
		health.settings = load("res://settings/attack.tres") as AttackSettings
		player.add_child(health)
		await get_tree().physics_frame
	health.hp = 2
	progress.add_xp(progress.xp_to_next())
	await get_tree().process_frame
	check("progress: a level up heals the player", health.hp == health.settings.max_hp, "hp %d" % health.hp)


func _test_scrap() -> void:
	var before := Wallet.balance()
	var w := spawner.spawn_walker(player.global_position)
	await get_tree().physics_frame
	w.apply_cut(["torso"], Vector3.UP, 0.6)
	for i in 5:
		await get_tree().physics_frame
	check("scrap: a kill pays scrap", Wallet.balance() >= before + Wallet.PER_KILL, str(Wallet.balance()))
	var have := Wallet.balance()
	check("scrap: spending takes it", Wallet.spend(2) and Wallet.balance() == have - 2, str(Wallet.balance()))
	check("scrap: you cant spend what you dont have", not Wallet.spend(have + 100), str(Wallet.balance()))


func _test_lobby() -> void:
	var lobby: Control = load("res://scenes/menu.tscn").instantiate()
	for c in main.get_node("HUD").get_children(): c.set("visible", false)
	add_child(lobby)
	await get_tree().process_frame
	check("lobby: the player stands in the lobby", lobby.get_node_or_null("HeroView/View/World/Hinge") != null)
	var play := lobby.get_node_or_null("Bottom/Play") as Button
	check("lobby: a big play button", play != null and play.text == "PLAY")
	var scrap := lobby.get_node_or_null("Scrap") as Label
	check("lobby: the scrap count is up top", scrap != null and scrap.text == "%d SCRAP" % Wallet.balance())
	play.pressed.emit()
	await get_tree().process_frame
	check("lobby: play opens the where to list", lobby.get_node("PlayPanel").visible)
	check("lobby: the list has chapters and the playground", lobby.get_node_or_null("PlayPanel/Box/Chapters") != null and lobby.get_node_or_null("PlayPanel/Box/Playground") != null)
	lobby.get_node("Bottom/Row/Shop").pressed.emit()
	await get_tree().process_frame
	check("lobby: shop opens and play closes", lobby.get_node("ShopPanel").visible and not lobby.get_node("PlayPanel").visible)
	lobby._show("")
	var view := lobby.get_node("HeroView") as Control
	var bottom := lobby.get_node("Bottom") as Control
	lobby.size = Vector2(1080, 1920)
	await get_tree().process_frame
	check("lobby: phone shape, the player above the buttons", view.size.x >= 1079.0 and bottom.position.y >= view.position.y + view.size.y)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://_shots")
	get_viewport().get_texture().get_image().save_png("res://_shots/lobby_phone.png")
	lobby.size = Vector2(2400, 1080)
	await get_tree().process_frame
	check("lobby: wide screen, the player beside the buttons", view.size.x < 1400.0 and bottom.position.x >= view.size.x)
	lobby.queue_free()


func _test_level() -> void:
	var run := main.get_node_or_null("LevelRun") as LevelRun
	check("level: the run node is in the yard", run != null)
	Levels.chapter = 0
	run.begin(1)
	run._corner_buttons()
	var hud := main.get_node("HUD/Combat")
	check("level: pause and lobby buttons are on the hud", hud.find_child("Pause", true, false) != null and hud.find_child("Lobby", true, false) != null)
	check("level: three stars hidden in the yard", run.stars.size() == 3)
	check("level: level 1 needs 10 kills", run.needed == 10, str(run.needed))
	player.teleport(run.stars[0].global_position * Vector3(1, 0, 1))
	for i in 5:
		await get_tree().physics_frame
	check("level: walking into a star picks it up", run.picked == 1 and not run.stars[0].visible, str(run.picked))
	for i in run.needed:
		var w := spawner.spawn_walker(player.global_position)
		await get_tree().physics_frame
		w.apply_cut(["torso"], Vector3.UP, 0.6)
		await get_tree().physics_frame
	for i in 5:
		await get_tree().physics_frame
	check("level: enough kills clears it", run.done and run.kills >= run.needed, str(run.kills))
	check("level: one star found, one star saved", Levels.stars(0, 1) == 1, str(Levels.stars(0, 1)))
	check("level: level 2 is open now, level 3 is not", Levels.unlocked(0, 2) and not Levels.unlocked(0, 3))
	check("level: the clear screen is up", main.get_node_or_null("HUD/Combat/LevelDone") != null)
	check("level: the clear screen goes back to the lobby", main.get_node("HUD/Combat/LevelDone").find_child("Next", true, false).text == "BACK TO LOBBY")


func _test_fists() -> void:
	check("fists: a new player only owns fists", Loadout.owned(0) and not Loadout.owned(1))
	check("fists: the katana waits for level 2 and 60 scrap", Loadout.price(1) == 60 and not Loadout.can_buy(1, 1))
	var sl := main.get_node("Slash") as Slasher
	var st := sl.stroke
	st.begin(Vector3(0.3, 0, 0.6), 2.6, 12.0, TAU)
	st.add(Vector3(0.8, 0, 0.6))
	check("fists: a short straight line is a jab", sl._punch_kind() == 0, str(sl._punch_kind()))
	st.begin(Vector3(0.3, 0, 1.2), 2.6, 12.0, TAU)
	st.add(Vector3(0.6, 0, 0.0))
	st.add(Vector3(0.3, 0, -1.0))
	check("fists: a line drawn up the screen is an uppercut", sl._punch_kind() == 2, str(sl._punch_kind()))
	st.begin(Vector3(-1.2, 0, 0.8), 2.6, 12.0, TAU)
	st.add(Vector3(0.0, 0, 1.4))
	st.add(Vector3(1.2, 0, 0.8))
	check("fists: a long curve is a hook", sl._punch_kind() == 1, str(sl._punch_kind()))
	check("fists: a punch reaches 0.45 m, not the drawn line", sl._fist_reach(Vector2.ZERO, Vector2(3, 0)).is_equal_approx(Vector2(0.45, 0)))
	st.reset()
	Loadout._owned[1] = true
	var before := Loadout.picked
	player._switch_weapon(1)
	check("switch: a swipe picks the next owned weapon", Loadout.picked != before and Loadout.owned(Loadout.picked), str(Loadout.picked))
	Loadout.pick(before)
	player.pivot.model.call("go_weapon", maxi(before, 1))
	Loadout._owned[1] = false


func _test_shop() -> void:
	var lobby: Control = load("res://scenes/menu.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	check("shop: the shop page only says not here yet", lobby.get_node_or_null("ShopPanel/Box/Not Here Yet") != null and lobby.get_node_or_null("ShopPanel/Box/Katana") == null)
	Wallet.add(60)
	check("shop: level 2 with the scrap buys the katana", Loadout.buy(1, 2) and Loadout.owned(1))
	Wallet.add(400)
	check("shop: level 3 with the scrap buys the big sword", Loadout.buy(2, 3) and Loadout.owned(2))
	check("shop: the big gun needs level 4", not Loadout.buy(3, 3) and Loadout.buy(3, 4))
	lobby.slot = 2
	lobby._show_slot()
	check("shop: the plate shows the owned big sword", lobby.slot_lbl.text == "BIG SWORD", lobby.slot_lbl.text)
	lobby.queue_free()


func _test_pages() -> void:
	Levels._stars.clear()
	var lobby: Control = load("res://scenes/menu.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	var c0 := lobby.get_node("ChaptersPanel/Box/Chapter0") as Button
	var c1 := lobby.get_node("ChaptersPanel/Box/Chapter1") as Button
	check("chapters: the junkyard is open, chapter 2 is locked", not c0.disabled and c1.disabled)
	check("chapters: four chapters", lobby.get_node_or_null("ChaptersPanel/Box/Chapter3") != null)
	check("chapters: chapter 2 says not here yet", c1.text.ends_with("NOT HERE YET"), c1.text)
	var l1 := lobby.get_node("LevelsPanel/Box/L1") as Button
	var l2 := lobby.get_node("LevelsPanel/Box/L2") as Button
	check("levels: level 1 open with its kill target, level 2 locked", not l1.disabled and l1.text == "LEVEL 1   10 KILLS" and l2.disabled and l2.text.ends_with("LOCKED"), l1.text)
	lobby.queue_free()
	Levels.set_stars(0, 1, 1)
	check("levels: clearing level 1 opens level 2", Levels.level_open(0, 2) and not Levels.level_open(0, 3))
	Levels._stars.clear()

func _test_gun() -> void:
	Loadout._owned[3] = true
	Loadout.pick(3)
	player.pivot.model.call("go_weapon", 3)
	var d := spawner.spawn_walker(player.global_position + Vector3(0, 0, -3))
	d.walking = false
	var cam := get_viewport().get_camera_3d()
	player._shoot(cam.unproject_position(d.global_position + Vector3.UP * 0.8))
	var shots := 0
	for c in player.get_parent().get_children():
		if c is Bullet:
			shots += 1
	check("gun: a tap fires a bullet", shots == 1, str(shots))
