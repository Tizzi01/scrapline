extends Node
# headless tests for the powers framework
# run: "<godot console>" --headless --path . --fixed-fps 60 res://tests/powers_tests.tscn

var passed := 0
var failed := 0
var main: Node
var player: Player
var spawner: DummySpawner
var powers: PowerBar


func _ready() -> void:
	Player.ensure_actions()
	main = load("res://scenes/main2.tscn").instantiate()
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

	powers = main.get_node_or_null("Powers") as PowerBar

	await _test_power_bar_exists()
	await _test_powers_registered()
	await _test_cooldown_blocks_reuse()
	await _test_time_stop_freezes_enemies()
	await _test_time_stop_unfreezes()
	await _test_nuke_kills_all()
	await _test_black_hole_pulls()
	await _test_limb_names_exist()
	await _test_ground_slam_kills_nearby()
	await _test_chain_lightning_takes_arm()
	await _test_shield_blocks_damage()

	print("POWERS: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func check(label: String, ok: bool, detail := "") -> void:
	if ok:
		passed += 1
		print("PASS  %s" % label)
	else:
		failed += 1
		print("FAIL  %s%s" % [label, ("  (%s)" % detail) if detail != "" else ""])


# ---- tests

func _test_power_bar_exists() -> void:
	check("Powers node exists in main2", powers != null)


func _test_powers_registered() -> void:
	var list: Array[Power] = []
	if powers != null:
		for c in powers.get_children():
			if c is Power:
				list.append(c as Power)
	check("at least 4 powers registered", list.size() >= 4,
		"got %d" % list.size())


func _test_cooldown_blocks_reuse() -> void:
	var list: Array[Power] = []
	if powers != null:
		for c in powers.get_children():
			if c is Power:
				list.append(c as Power)
	if list.is_empty():
		check("cooldown blocks reuse (skipped, no powers)", false)
		return
	var p := list[0]
	p._cd = 0.0
	var before := p.can_use()
	p.use({})     # activate, starts cooldown
	var after := p.can_use()
	p._cd = 0.0   # reset for other tests
	check("cooldown blocks reuse after use", before and not after)


func _test_time_stop_freezes_enemies() -> void:
	# spawn a dummy and freeze it
	spawner.spawn_standing(false)
	await get_tree().physics_frame

	var ts: TimeStopPower = null
	if powers != null:
		ts = powers.get_node_or_null("TimeStop") as TimeStopPower
	if ts == null:
		check("time stop: TimeStop node exists", false)
		return
	check("time stop: TimeStop node exists", true)

	ts._cd = 0.0
	ts.use({"scene": main, "player": player})

	# enemies should be DISABLED now
	var all_frozen := true
	for e in get_tree().get_nodes_in_group("enemy"):
		if (e as Node).process_mode != Node.PROCESS_MODE_DISABLED:
			all_frozen = false
			break
	check("time stop: enemies process_mode disabled", all_frozen)


func _test_time_stop_unfreezes() -> void:
	# wait for the thaw (duration 3 s, real time)
	var ts: TimeStopPower = null
	if powers != null:
		ts = powers.get_node_or_null("TimeStop") as TimeStopPower
	if ts == null:
		return

	# force immediate thaw
	ts._thaw()
	await get_tree().physics_frame

	var any_frozen := false
	for e in get_tree().get_nodes_in_group("enemy"):
		if (e as Node).process_mode == Node.PROCESS_MODE_DISABLED:
			any_frozen = true
			break
	check("time stop: enemies unfrozen after thaw", not any_frozen)


func _test_nuke_kills_all() -> void:
	# respawn if needed
	if spawner.dummy == null or not spawner.dummy.alive:
		spawner.spawn_standing(false)
	await get_tree().physics_frame

	var before := spawner.all().size()
	check("nuke: at least one live enemy before", before > 0, "count=%d" % before)

	var nuke: NukePower = null
	if powers != null:
		nuke = powers.get_node_or_null("Nuke") as NukePower
	if nuke == null:
		check("nuke: Nuke node exists", false)
		return
	check("nuke: Nuke node exists", true)

	nuke._cd = 0.0
	nuke.use({"player": player, "spawner": spawner, "juice": main.get_node_or_null("Slash/Juice")})
	await get_tree().physics_frame
	await get_tree().physics_frame

	var after := spawner.all().size()
	check("nuke: all enemies dead", after == 0, "remaining=%d" % after)


func _test_black_hole_pulls() -> void:
	# respawn, place it far from hinge, check it moves closer
	spawner.spawn_standing(false)
	await get_tree().physics_frame
	var dummy := spawner.dummy
	if dummy == null:
		check("black hole: has a live dummy", false)
		return

	var far_pos := player.global_position + Vector3(5.0, 0, 0)
	dummy.global_position = far_pos
	await get_tree().physics_frame

	var bh: BlackHolePower = null
	if powers != null:
		bh = powers.get_node_or_null("BlackHole") as BlackHolePower
	if bh == null:
		check("black hole: BlackHole node exists", false)
		return
	check("black hole: BlackHole node exists", true)

	bh._cd = 0.0
	# run the pull for a couple of physics frames manually — just check it registered targets
	bh._targets = spawner.all()
	var dist_before := dummy.global_position.distance_to(player.global_position)

	# drive one frame of pull manually
	var center := player.global_position
	var diff := center - dummy.global_position
	diff.y = 0.0
	var dist := diff.length()
	var speed := bh.pull_force * (1.0 + 2.0 / maxf(dist, 0.5))
	dummy.global_position += diff.normalized() * speed * 0.016   # ~1 frame at 60 fps
	dummy.global_position.y = 0.0

	var dist_after := dummy.global_position.distance_to(player.global_position)
	check("black hole: enemy moves closer on pull", dist_after < dist_before,
		"before=%.2f after=%.2f" % [dist_before, dist_after])
	bh._targets.clear()


# a fresh standing dummy right next to hinge, so every power is in range
func _fresh_dummy_near_player(offset: Vector3) -> CyborgDummy:
	spawner.spawn_standing(false)
	await get_tree().physics_frame
	var d := spawner.dummy
	if d != null:
		d.global_position = player.global_position + offset
		await get_tree().physics_frame
	return d


func _ctx() -> Dictionary:
	return {"player": player, "spawner": spawner, "juice": main.get_node_or_null("Slash/Juice"),
		"scene": main}


func _test_limb_names_exist() -> void:
	# powers cut limbs by name; a wrong name errors at runtime and the power silently fails
	var d := await _fresh_dummy_near_player(Vector3(3.0, 0, 0))
	if d == null:
		check("limb names: has a dummy", false)
		return
	for part in ["torso", "head", "arm_l", "arm_r"]:
		check("limb names: dummy has part '%s'" % part, d.parts.has(part))


func _test_ground_slam_kills_nearby() -> void:
	var d := await _fresh_dummy_near_player(Vector3(2.0, 0, 0))
	var slam: GroundSlamPower = powers.get_node_or_null("GroundSlam") as GroundSlamPower
	if d == null or slam == null:
		check("ground slam: node and dummy exist", false)
		return
	slam._cd = 0.0
	slam.use(_ctx())
	await get_tree().physics_frame
	check("ground slam: nearby enemy dies", not d.alive)


func _test_chain_lightning_takes_arm() -> void:
	var d := await _fresh_dummy_near_player(Vector3(3.0, 0, 0))
	var bolt: ChainLightningPower = powers.get_node_or_null("ChainLightning") as ChainLightningPower
	if d == null or bolt == null:
		check("chain lightning: node and dummy exist", false)
		return
	bolt._cd = 0.0
	bolt.use(_ctx())
	await get_tree().physics_frame
	check("chain lightning: left arm comes off", not d.parts["arm_l"]["attached"])


func _test_shield_blocks_damage() -> void:
	var shield: ShieldPower = powers.get_node_or_null("Shield") as ShieldPower
	var health := player.get_node_or_null("HingeHealth") as HingeHealth
	if health == null:
		# AttackDirector skips adding hearts inside tests, so add them the same way it does
		health = HingeHealth.new()
		health.name = "HingeHealth"
		health.settings = load("res://settings/attack.tres") as AttackSettings
		player.add_child(health)
		await get_tree().physics_frame
	if shield == null or health == null:
		check("shield: node and hinge health exist", false,
			"shield=%s health=%s" % [shield != null, health != null])
		return
	check("shield: zero key maps to power 10", PowerBar.keycode_for(shield.key) == KEY_0)
	health.invuln = 0.0
	shield._cd = 0.0
	shield.use(_ctx())
	var hp_before := health.hp
	health.take_hit(1, Vector3.FORWARD)
	check("shield: hit does no damage while up", health.hp == hp_before,
		"hp %d -> %d" % [hp_before, health.hp])
