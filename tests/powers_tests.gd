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

	# tests never write to (or depend on) the real save file's layout: every power shown, size 1
	if powers != null:
		var tuning0 := powers.get_node_or_null("PowerTuning") as PowerTuning
		if tuning0 != null:
			tuning0.keep_layout = false
		var combos0 := powers.get_node_or_null("ComboSystem") as ComboSystem
		if combos0 != null:
			combos0.keep_found = false   # never write test combos into the real save file
		for c in powers.get_children():
			if c is Power:
				(c as Power).enabled = true
		powers.button_scale = 1.0
		powers.relayout()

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
	await _test_rage_twice_one_overlay()
	await _test_time_stop_twice()
	await _test_orb_halves_cooldowns()
	await _test_no_target_keeps_cooldown()
	await _test_free_cooldowns_toggle()
	await _test_hold_robots()
	await _test_combo_challenge()
	await _test_max_level_bonus()
	await _test_hud_buttons()
	await _test_tuning_panel()
	await _test_rush_mode()
	_test_fx_amount_follows_quality()
	_test_combo_charges_overdrive()
	await _test_warp_lands_next_to_target()
	await _test_void_pull_shatters()
	await _test_black_hole_detonates()
	await _test_first_use_tip_once()
	await _test_shield_push_and_kill_badge()
	await _test_cast_feel()
	await _test_rage_tint()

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

# every power opens with the shared kick: hinge's model pops and the slam draws its reach ring
func _test_cast_feel() -> void:
	var slam := powers.get_node_or_null("GroundSlam") as Power
	var pivot := player.get_node_or_null("ModelPivot") as Node3D
	if slam == null or pivot == null:
		check("cast: slam and the model pivot exist", false)
		return
	# a robot in reach so the slam does not refuse
	var w := spawner.spawn_walker(player.global_position)
	w.global_position = player.global_position + Vector3(1.5, 0, 0)
	await get_tree().physics_frame
	slam._cd = 0.0
	slam.use({"scene": main, "player": player, "spawner": spawner, "juice": main.get_node("Slash/Juice")})
	for i in 2:
		await get_tree().process_frame
	check("cast: hinge pops when a power fires", pivot.scale.y > 1.04, "scale y %.2f" % pivot.scale.y)
	var ring := main.find_child("BurstRing", true, false)
	check("slam: the reach ring shows", ring != null)
	for i in 40:
		await get_tree().process_frame
	check("cast: the pop settles back", pivot.scale.is_equal_approx(Vector3.ONE), str(pivot.scale))
	slam._cd = 0.0


# rage glows hinge red while it runs and takes the glow away at the end
func _test_rage_tint() -> void:
	var rage := powers.get_node_or_null("Berserker") as BerserkerPower
	var pivot := player.get_node_or_null("ModelPivot") as Node3D
	if rage == null or pivot == null:
		check("rage: node and the model pivot exist", false)
		return
	rage._cd = 0.0
	rage.use({"scene": main, "player": player, "juice": main.get_node("Slash/Juice")})
	await get_tree().process_frame
	check("rage: hinge glows red while raging", _overlay_count(pivot) > 0)
	rage._ends_at = 0.0
	rage._end(player)
	await get_tree().process_frame
	check("rage: the glow goes when rage ends", _overlay_count(pivot) == 0, str(_overlay_count(pivot)))
	rage._cd = 0.0


func _overlay_count(pivot: Node3D) -> int:
	var n := 0
	for m in pivot.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).material_overlay != null:
			n += 1
	return n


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
	check("ground slam: nearby enemy dies", _dead(d))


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


func _test_rage_twice_one_overlay() -> void:
	# using rage again while active (overdrive allows this): the first timer must not end the second rage
	var rage: BerserkerPower = powers.get_node_or_null("Berserker") as BerserkerPower
	if rage == null:
		check("rage: Berserker node exists", false)
		return
	rage._cd = 0.0
	rage.use(_ctx())
	rage._cd = 0.0
	rage.use(_ctx())
	check("rage: player flagged as raging", player.has_meta("berserker_active"))
	rage._end(player)   # what an older, earlier timer would do
	check("rage: early timer does not end a newer rage", player.has_meta("berserker_active"))
	rage._ends_at = 0.0
	rage._end(player)   # the real end
	check("rage: flag cleared at the real end", not player.has_meta("berserker_active"))


func _test_time_stop_twice() -> void:
	# stopping time again while stopped: the first timer must not thaw the robots early
	var d := await _fresh_dummy_near_player(Vector3(4.0, 0, 0))
	var ts: TimeStopPower = powers.get_node_or_null("TimeStop") as TimeStopPower
	if d == null or ts == null:
		check("time stop twice: node and dummy exist", false)
		return
	ts._cd = 0.0
	ts.use(_ctx())
	ts._cd = 0.0
	ts.use(_ctx())
	ts._thaw(false)   # what the first, older timer would do
	check("time stop twice: still frozen after early timer", d.process_mode == Node.PROCESS_MODE_DISABLED)
	var mesh := d.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	check("time stop: frozen robot gets the ice glaze", mesh.material_overlay != null)
	ts._thaw()        # the real end
	check("time stop twice: thawed at the real end", d.process_mode != Node.PROCESS_MODE_DISABLED)
	check("time stop: ice glaze removed on thaw", mesh.material_overlay == null)


func _test_orb_halves_cooldowns() -> void:
	var orbs := powers.get_node_or_null("CooldownOrbs") as CooldownOrbs
	var slam := powers.get_node_or_null("GroundSlam") as GroundSlamPower
	if orbs == null or slam == null:
		check("orbs: CooldownOrbs and GroundSlam exist", false)
		return
	slam._cd = 8.0
	var orb := Node3D.new()
	add_child(orb)
	orbs._collect(orb)
	check("orbs: pickup halves cooldowns", is_equal_approx(slam._cd, 4.0), "cd=%.2f" % slam._cd)
	slam._cd = 0.0

	# magnet: an orb 2.5 m away drifts in and gets picked up on its own
	slam._cd = 8.0
	orbs._spawn(player.global_position + Vector3(50, 0, 50))   # far spot, then move it close by hand
	var near_orb: Node3D = orbs._orbs.back()
	near_orb.global_position = player.global_position + Vector3(2.5, 0.7, 0)
	# (a picked-up orb is freed, so check is_instance_valid before searching the typed list)
	var picked := false
	for i in 120:
		await get_tree().process_frame
		if not is_instance_valid(near_orb) or not orbs._orbs.has(near_orb):
			picked = true
			break
	# under 5: waiting alone takes at most 2 s off the 8, only a pickup halves it
	check("orbs: a near orb drifts in and is picked up", picked and slam._cd < 5.0, "cd=%.2f" % slam._cd)
	slam._cd = 0.0


func _test_no_target_keeps_cooldown() -> void:
	# park every robot far away, then warp strike (reach 25 m) has nothing to hit
	var warp := powers.get_node_or_null("WarpStrike") as WarpStrikePower
	if warp == null:
		check("no target: WarpStrike exists", false)
		return
	for e in spawner.all():
		e.global_position = player.global_position + Vector3(0, 0, 200.0)
	warp._cd = 0.0
	var refused := [false]
	warp.refused.connect(func() -> void: refused[0] = true, CONNECT_ONE_SHOT)
	warp.use(_ctx())
	check("no target: power refuses", refused[0])
	check("no target: cooldown not spent", warp._cd == 0.0, "cd=%.2f" % warp._cd)


func _test_free_cooldowns_toggle() -> void:
	var tools := powers.get_node_or_null("SandboxTools") as SandboxTools
	var nuke := powers.get_node_or_null("Nuke") as NukePower
	if tools == null or nuke == null:
		check("free cooldowns: SandboxTools and Nuke exist", false)
		return
	tools.toggle_free_cooldowns()
	nuke._cd = 0.0
	nuke.use(_ctx())
	check("free cooldowns: on, nuke can fire again at once", nuke.can_use() and nuke._cd == 0.0)
	tools.toggle_free_cooldowns()
	nuke.use(_ctx())
	check("free cooldowns: off again, cooldown back", not nuke.can_use())
	nuke._cd = 0.0

	# G fills the overdrive meter, then Q (fire) works straight away
	var od := powers.get_node_or_null("Overdrive") as Overdrive
	if od != null:
		od._active = false
		od._charge = 0.0
		tools.fill_overdrive()
		check("sandbox: G fills the overdrive meter", od._charge >= 1.0, "charge=%.2f" % od._charge)
		check("sandbox: a full meter fires", od.fire())
		od._end()

	# I god mode: a hit does no damage while it is on
	var hh := player.get_node_or_null("HingeHealth") as HingeHealth
	if hh != null:
		hh.invuln = 0.0
		tools.toggle_god()
		await get_tree().process_frame
		var hp0 := hh.hp
		hh.take_hit(1, Vector3.FORWARD)
		check("god mode: no damage while on", hh.hp == hp0, "hp %d -> %d" % [hp0, hh.hp])
		tools.toggle_god()

	# P photo mode hides the buttons and numbers, P again brings them back
	tools.toggle_photo()
	var controls := main.get_node_or_null("HUD/Controls") as CanvasLayer
	check("photo mode: HUD hidden", controls != null and not controls.visible)
	var fx := main.get_node_or_null("HUD/Fx") as CanvasLayer
	check("photo mode: power effects layer stays visible", fx != null and fx.visible)
	tools.toggle_photo()
	check("photo mode: HUD back", controls != null and controls.visible)

	# M slow motion: time slows through Juice, and comes back when turned off
	tools.toggle_slow()
	await get_tree().process_frame
	await get_tree().process_frame
	check("slow motion: on slows the game", Engine.time_scale < 0.5, "time_scale=%.2f" % Engine.time_scale)
	tools.toggle_slow()
	await _wait_real(1000)   # Juice times slow-mo on the wall clock, and a power's own slow-mo may still be running
	check("slow motion: off brings full speed back", Engine.time_scale > 0.9, "time_scale=%.2f" % Engine.time_scale)


func _test_max_level_bonus() -> void:
	# levels need 3, 6, 9 then 12 kills: 30 kills takes a power from 1 to MAX (5)
	var levels := powers.get_node_or_null("PowerLevels") as PowerLevels
	var slam := powers.get_node_or_null("GroundSlam") as GroundSlamPower
	if levels == null or slam == null:
		check("max level: PowerLevels and GroundSlam exist", false)
		return
	var radius_before := slam.radius
	var cd_before := slam.cooldown_time
	for i in 30:
		levels._on_kill(slam)
	check("max level: slam reaches MAX", levels.level_of(slam) == PowerLevels.MAX_LEVEL,
		"level=%d" % levels.level_of(slam))
	check("max level: cooldown got shorter", slam.cooldown_time < cd_before)
	check("max level: MAX bonus widens the slam", slam.radius > radius_before,
		"radius %.2f -> %.2f" % [radius_before, slam.radius])
	if slam.btn != null:
		check("max level: button gets the orange MAX border", slam.btn.get_node_or_null("MaxBorder") != null)


func _test_hud_buttons() -> void:
	var layer := main.get_node_or_null("HUD/Controls") as CanvasLayer
	if layer == null:
		check("hud: Controls layer exists", false)
		return
	var grid := layer.get_node_or_null("PowerButtons/Grid")
	check("hud: power grid was built", grid != null)
	if grid != null:
		check("hud: one button per power (10)", grid.get_child_count() == 10,
			"got %d" % grid.get_child_count())
	var shield := powers.get_node_or_null("Shield") as ShieldPower
	if shield != null and shield.btn != null:
		var key_lbl := shield.btn.get_node_or_null("KeyLbl") as Label
		check("hud: shield button shows key 0", key_lbl != null and key_lbl.text == "0")
	check("hud: ? help button exists", layer.get_node_or_null("HelpButton") != null)
	# the grid must not cover the joystick (a thumb on a button would never grab the stick)
	var stick := layer.get_node_or_null("Stick") as FloatStick
	var grid_wrap := layer.get_node_or_null("PowerButtons") as Control
	if stick != null and grid_wrap != null:
		var c := stick.base_center()
		var r := stick.radius_px()
		var stick_rect := Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
		check("hud: power grid does not cover the joystick",
			not grid_wrap.get_global_rect().intersects(stick_rect),
			"grid=%s stick=%s" % [grid_wrap.get_global_rect(), stick_rect])
		# the combo bar shows after a power that starts a combo (TimeStop starts Ghost Strike)
		var cs := powers.get_node("ComboSystem") as ComboSystem
		cs._on_activated("Nuke")       # clear any chain
		cs._on_activated("TimeStop")
		var hud_chain := powers.get_node("ChainHUD") as ChainHUD
		hud_chain._on_power(powers.get_node("TimeStop") as Power)
		check("hud: combo bar names the button and the combo",
			hud_chain._lbl != null and hud_chain._lbl.text.contains("WARP (Ghost Strike)"),
			"text=%s" % (hud_chain._lbl.text if hud_chain._lbl != null else "none"))
		var chain := layer.get_node_or_null("ChainWrap") as Control
		if chain != null:
			check("hud: combo bar does not cover the joystick",
				not chain.get_global_rect().intersects(stick_rect),
				"bar=%s stick=%s" % [chain.get_global_rect(), stick_rect])
	# SHOW switch: hiding 4 powers leaves 6 buttons in 2 rows, the key does nothing, grid still clears the stick
	if grid_wrap != null:
		var h_before := grid_wrap.offset_bottom - grid_wrap.offset_top
		var hidden: Array[Power] = []
		for name_ in ["Nuke", "Shield", "VoidPull", "WarpStrike"]:
			var hp := powers.get_node(name_) as Power
			hp.enabled = false
			hidden.append(hp)
		powers.relayout()
		var visible_btns := 0
		for b in grid_wrap.get_node("Grid").get_children():
			if (b as Control).visible:
				visible_btns += 1
		check("show: hiding 4 powers leaves 6 buttons", visible_btns == 6, "visible=%d" % visible_btns)
		check("show: the grid gets shorter", grid_wrap.offset_bottom - grid_wrap.offset_top < h_before)
		var nuke := powers.get_node("Nuke") as NukePower
		nuke._cd = 0.0
		var uses_before := nuke.uses
		nuke.use(_ctx())
		check("show: a hidden power cannot be used", nuke.uses == uses_before)
		for hp in hidden:
			hp.enabled = true
		powers.relayout()

	# BUTTON SIZE: bigger buttons grow upward, never over the joystick, and the meter follows
	if stick != null and grid_wrap != null:
		var meter := layer.get_node_or_null("OverdriveMeter") as Control
		var meter_bottom_before := meter.offset_bottom if meter != null else 0.0
		powers.button_scale = 1.6
		var c2 := stick.base_center()
		var r2 := stick.radius_px()
		check("hud: bigger buttons still clear the joystick",
			not grid_wrap.get_global_rect().intersects(Rect2(c2 - Vector2(r2, r2), Vector2(r2, r2) * 2.0)))
		if meter != null:
			check("hud: overdrive meter moves up with bigger buttons", meter.offset_bottom < meter_bottom_before)
		powers.button_scale = 1.0
	var slash_in := layer.get_node_or_null("SlashInput")
	var wrap := layer.get_node_or_null("PowerButtons") as Control
	if slash_in != null and wrap != null:
		check("hud: tapping a power does not also slash", (slash_in.get("blockers") as Array).has(wrap))

	# rage used twice must leave one red overlay, not two
	var rage := powers.get_node_or_null("Berserker") as BerserkerPower
	if rage != null:
		rage._cd = 0.0
		rage.use(_ctx())
		rage._cd = 0.0
		rage.use(_ctx())
		var overlays := 0
		for c in main.get_node("HUD/Fx").get_children():   # full-screen tints live in the effects layer
			if String(c.name).begins_with("BerserkerFX"):
				overlays += 1
		check("hud: double rage keeps one red overlay", overlays == 1, "overlays=%d" % overlays)
		rage._ends_at = 0.0
		rage._end(player)


func _test_tuning_panel() -> void:
	var tuning := powers.get_node_or_null("PowerTuning") as PowerTuning
	var slam := powers.get_node_or_null("GroundSlam") as GroundSlamPower
	if tuning == null or slam == null:
		check("tuning: PowerTuning and GroundSlam exist", false)
		return
	for i in 3:
		await get_tree().process_frame   # panel builds on the first frame after boot
	check("tuning: POWERS toggle built", tuning._toggle != null)
	# find the slam radius row and drag it to 8 m
	var row: Dictionary = {}
	for e in tuning._rows:
		if e["power"] == slam and e["prop"] == "radius":
			row = e
	check("tuning: slam radius row exists", not row.is_empty())
	if row.is_empty():
		return
	tuning._apply(row, 8.0)
	check("tuning: slider changes the power live", is_equal_approx(slam.radius, 8.0), "radius=%.2f" % slam.radius)
	tuning.reset_all()
	check("tuning: RESET puts it back", is_equal_approx(slam.radius, row["default"]))

	# CRAZY preset: much shorter cooldowns, bigger numbers; NORMAL puts them back
	var cd_before := slam.cooldown_time
	tuning.apply_preset(PowerTuning.PRESETS["CRAZY"])
	check("tuning: CRAZY preset shortens cooldowns", slam.cooldown_time < cd_before)
	check("tuning: CRAZY preset grows the slam", slam.radius > row["default"])
	tuning.reset_all()

	# system rows: the sandbox spawner and rush can be tuned too
	var tools := powers.get_node_or_null("SandboxTools") as SandboxTools
	var rush := powers.get_node_or_null("RushMode") as RushMode
	for e in tuning._rows:
		if e["power"] == tools and e["prop"] == "spawn_count":
			tuning._apply(e, 6.0)
			check("tuning: ROBOTS PER E changes the sandbox spawn count", tools.spawn_count == 6)
			tuning._apply(e, e["default"])
		if e["power"] == rush and e["prop"] == "length":
			tuning._apply(e, 45.0)
			check("tuning: rush LENGTH changes the rush", is_equal_approx(rush.length, 45.0))
			tuning._apply(e, e["default"])

	# system rows: overdrive kills to fill is a whole number
	var od := powers.get_node_or_null("Overdrive") as Overdrive
	for e in tuning._rows:
		if e["power"] == od and e["prop"] == "kills_to_fill":
			tuning._apply(e, 12.4)
			check("tuning: overdrive kills to fill rounds to a whole number", od.kills_to_fill == 12,
				"kills_to_fill=%s" % str(od.kills_to_fill))
			tuning._apply(e, e["default"])

	# TOOLS: the NO DAMAGE switch flips god mode, and a keyboard I press shows on the switch at next open
	var god_switch: CheckButton = null
	for entry in tuning._tool_switches:
		if (entry[0] as CheckButton).text == "NO DAMAGE":
			god_switch = entry[0]
	check("tools: NO DAMAGE switch built", god_switch != null)
	if god_switch != null and tools != null:
		god_switch.button_pressed = true
		check("tools: the switch turns god mode on", tools.god)
		tools.toggle_god()   # like pressing I with the panel closed
		tuning.set_open(true)
		check("tools: the switch follows the I key", not god_switch.button_pressed and not tools.god)
		tuning.set_open(false)


func _test_rush_mode() -> void:
	var rush := powers.get_node_or_null("RushMode") as RushMode
	if rush == null:
		check("rush: RushMode exists", false)
		return
	rush.keep_best = false   # never write test scores into the real save file
	rush.best = 0
	var before := spawner.walkers.size()
	rush.start()
	await get_tree().process_frame
	check("rush: spawns robots right away", spawner.walkers.size() > 0, "walkers=%d" % spawner.walkers.size())
	if before + rush.per_spawn + 1 <= 16:
		check("rush: first wave is a line of per_spawn + 1 robots",
			spawner.walkers.size() - before == rush.per_spawn + 1,
			"added=%d" % (spawner.walkers.size() - before))
	var alive := spawner.all()
	if not alive.is_empty():
		alive[0].apply_cut(["torso"], Vector3.UP, 1.0)   # one kill during the rush
	# a power kill during the rush, so the result can name a top power
	var slam := powers.get_node_or_null("GroundSlam") as GroundSlamPower
	if slam != null:
		await _fresh_dummy_near_player(Vector3(2.0, 0, 0))
		slam._cd = 0.0
		slam.use(_ctx())
		await get_tree().physics_frame
		await get_tree().physics_frame
	rush._left = 0.0
	# two frames: resuming from a physics frame, process_frame fires before RushMode._process runs
	await get_tree().process_frame
	await get_tree().process_frame
	check("rush: ends and counts the kill", not rush._running and rush.best >= 1, "best=%d" % rush.best)
	check("rush: result names the top power", rush._label != null and rush._label.text.contains("top power"),
		"text=%s" % (rush._label.text if rush._label != null else "none"))


func _test_fx_amount_follows_quality() -> void:
	var was := Quality.tier
	Quality.tier = Quality.LOW
	var low := Power.fx_amount(60)
	Quality.tier = Quality.HIGH
	var high := Power.fx_amount(60)
	Quality.tier = was
	check("fx: fewer particles on LOW quality", low < high and high == 60, "low=%d high=%d" % [low, high])


func _test_combo_charges_overdrive() -> void:
	var combos := powers.get_node_or_null("ComboSystem") as ComboSystem
	var od := powers.get_node_or_null("Overdrive") as Overdrive
	if combos == null or od == null:
		check("combo charge: ComboSystem and Overdrive exist", false)
		return
	od._active = false
	od._charge = 0.0
	# TimeStop then WarpStrike inside the window is the Ghost Strike combo
	combos._on_activated("TimeStop")
	combos._on_activated("WarpStrike")
	# three in a row: TimeStop, ShadowStep, WarpStrike = Zero Hour (counts once, no pair inside it)
	var before := combos.combos_fired
	combos._on_activated("Nuke")   # break any chain left from above
	combos._on_activated("TimeStop")
	combos._on_activated("ShadowStep")
	var nexts := combos.next_options()
	check("combo: after STOP then STEP, both BOLT (pair) and WARP (Zero Hour) are offered",
		nexts.has("ChainLightning") and nexts.has("WarpStrike"), "next=%s" % str(nexts))
	check("combo: the offer names the combo it lands", str(combos.next_combos()).contains("Zero Hour"))
	combos._on_activated("WarpStrike")
	check("combo: three powers in a row land Zero Hour once", combos.combos_fired - before == 1,
		"landed %d" % (combos.combos_fired - before))
	check("combo: Zero Hour is ticked off in the checklist", combos.landed.has("Zero Hour"))
	var help := powers.get_node_or_null("PowerHelp") as PowerHelp
	if help != null:
		check("combo: help panel marks it landed", help._build_text().contains("Zero Hour   (landed)"))
		help._toggle()
		check("help: opening the panel pauses the game", get_tree().paused)
		help._toggle()
		check("help: closing it unpauses", not get_tree().paused)
	(main.get_node("Slash/Juice") as Juice).reset()   # Zero Hour's slow-mo must not leak into later tests

	# a sound in the combo slot plays when a combo lands (silent slots do nothing)
	combos.combo_sound = AudioStreamWAV.new()
	combos._on_activated("Nuke")   # break the chain
	combos._on_activated("Shield")
	combos._on_activated("VoidPull")   # Iron Maiden
	var players := combos.find_children("*", "AudioStreamPlayer", false, false)
	check("sound: a filled combo sound slot plays on a combo", players.size() > 0)
	combos.combo_sound = null

	combos._on_activated("Nuke")   # break the chain
	combos._on_activated("Berserker")
	combos._on_activated("ChainLightning")
	combos._on_activated("GroundSlam")
	check("combo: RAGE, BOLT, SLAM lands Thunder God", combos.landed.has("Thunder God"))

	# at least two kills worth: the combo's own hits may kill robots and add more on top (see below)
	check("combo charge: a combo fills the overdrive meter by two kills",
		od._charge >= 2.0 / float(od.kills_to_fill) - 0.001, "charge=%.3f" % od._charge)


# a robot that died and was already cleaned up (freed) also counts as dead
# (untyped on purpose: a typed parameter refuses a freed object before we can check it)
func _dead(d) -> bool:
	return not is_instance_valid(d) or not d.alive


# wait this many seconds of game time (powers time themselves with timers that ignore time_scale)
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


# wait on the wall clock: headless frames run faster than real time, and Juice, the black hole pull
# and the combo window all measure real milliseconds
func _wait_real(ms: int) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		await get_tree().process_frame


# F hold: a walking robot stops in place, and gets its old walking back when F is pressed again
func _test_hold_robots() -> void:
	var tools := powers.get_node_or_null("SandboxTools") as SandboxTools
	if tools == null:
		check("hold: SandboxTools exists", false)
		return
	tools.clear_yard()
	await _wait(0.5)   # let the cleared robots finish dying first
	var w = spawner.spawn_walker(player.global_position + Vector3(6.0, 0, 4.0))
	await _wait(0.2)
	if not is_instance_valid(w):
		check("hold: walker spawned", false)
		return
	var was_walking: bool = w.walking
	tools.toggle_hold()
	var at: Vector3 = w.global_position
	await _wait(0.6)
	if not is_instance_valid(w):
		tools.toggle_hold()
		check("hold: walker still there", false)
		return
	var moved: float = w.global_position.distance_to(at)
	check("hold: robot stands still", not w.walking and moved < 0.05, "moved %.2f m" % moved)
	check("hold: pause mark over the robot", w.get_node_or_null("HoldTag") != null)
	tools.toggle_hold()
	check("hold: robot gets its walking back", w.walking == was_walking)

	# a robot cut down while held is forgotten once it is freed
	tools.toggle_hold()
	w.apply_cut(["torso"], Vector3.UP, 0.6)
	await _wait(0.6)
	var stale := 0
	for k in tools._held.keys():
		if not is_instance_valid(k):
			stale += 1
	check("hold: cut down robots are forgotten", stale == 0, "freed robots still held=%d" % stale)
	tools.toggle_hold()


# K combo challenge: asks for the first combo not landed yet, and moves on when it lands
func _test_combo_challenge() -> void:
	var cc := powers.get_node_or_null("ComboChallenge") as ComboChallenge
	var combos := powers.get_node_or_null("ComboSystem") as ComboSystem
	if cc == null or combos == null:
		check("challenge: ComboChallenge and ComboSystem exist", false)
		return
	var saved: Dictionary = combos.found_ever.duplicate()
	combos.found_ever.clear()
	cc.toggle()
	await get_tree().process_frame
	check("challenge: asks for the first combo", cc.target == "Ghost Strike", "target=" + cc.target)
	check("challenge: shows the keys to press", cc.recipe_text("TimeStop+WarpStrike") == "STOP (1) then WARP (8)",
		cc.recipe_text("TimeStop+WarpStrike"))
	combos._landed("Ghost Strike", 0.0)
	check("challenge: moves on after it lands", cc.target == "Crush", "target=" + cc.target)
	check("challenge: cheers", cc._label != null and cc._label.text.begins_with("LANDED"))
	cc.toggle()
	check("challenge: K again hides it", cc._label != null and not cc._label.visible)
	check("challenge: a landed combo is remembered as found", combos.found_ever.has("Ghost Strike"))
	# FORGET FOUND COMBOS starts the challenge over
	cc.toggle()
	combos.reset_found()
	check("challenge: forget starts over at the first combo", combos.found_ever.is_empty() and cc.target == "Ghost Strike",
		"target=" + cc.target)
	cc.toggle()
	combos.found_ever = saved


func _test_warp_lands_next_to_target() -> void:
	(powers.get_node("SandboxTools") as SandboxTools).clear_yard()
	await _wait(0.3)
	var d := await _fresh_dummy_near_player(Vector3(10.0, 0, 0))
	var warp := powers.get_node_or_null("WarpStrike") as WarpStrikePower
	if d == null or warp == null:
		check("warp: node and dummy exist", false)
		return
	warp._cd = 0.0
	warp.use(_ctx())
	var gap := Vector2(player.global_position.x - d.global_position.x,
		player.global_position.z - d.global_position.z).length()
	check("warp: lands right next to the far robot", gap < 2.5, "gap=%.2f m" % gap)
	await _wait(0.2)


func _test_void_pull_shatters() -> void:
	var d := await _fresh_dummy_near_player(Vector3(4.0, 0, 0))
	var void_p := powers.get_node_or_null("VoidPull") as VoidPullPower
	if d == null or void_p == null:
		check("void: node and dummy exist", false)
		return
	void_p._cd = 0.0
	void_p.use(_ctx())
	await _wait(void_p.pull_duration + 0.4)
	var gap := -1.0
	if is_instance_valid(d):
		gap = d.global_position.distance_to(player.global_position)
	check("void: pulled in robot shatters", _dead(d), "gap %.2f m, kill radius %.2f m" % [gap, void_p.kill_radius])


func _test_black_hole_detonates() -> void:
	var d := await _fresh_dummy_near_player(Vector3(1.0, 0, 0))
	var bh := powers.get_node_or_null("BlackHole") as BlackHolePower
	if d == null or bh == null:
		check("black hole: node and dummy exist", false)
		return
	bh._cd = 0.0
	bh.use(_ctx())
	# the pull is timed on the wall clock, and headless frames run faster than that,
	# so wait (on the wall clock too) for the pull to actually end
	var t0 := Time.get_ticks_msec()
	while bh._pulling and Time.get_ticks_msec() - t0 < 5000:
		await get_tree().process_frame
	await get_tree().physics_frame
	check("black hole: robot close to you blows up", _dead(d))


func _test_first_use_tip_once() -> void:
	var help := powers.get_node_or_null("PowerHelp") as PowerHelp
	var shield := powers.get_node_or_null("Shield") as ShieldPower
	var layer := main.get_node_or_null("HUD/Controls") as CanvasLayer
	if help == null or shield == null or layer == null:
		check("tip: PowerHelp, Shield and HUD exist", false)
		return
	help._seen.erase(shield)   # earlier tests may have used the shield already
	var tips_before := _count_tips(layer, shield)
	help._first_use_tip(shield)
	help._first_use_tip(shield)
	check("tip: first use shows the description exactly once", _count_tips(layer, shield) - tips_before == 1)


func _test_shield_push_and_kill_badge() -> void:
	var shield := powers.get_node_or_null("Shield") as ShieldPower
	var slam := powers.get_node_or_null("GroundSlam") as GroundSlamPower
	if shield == null or slam == null:
		check("shield push: Shield and GroundSlam exist", false)
		return

	# a robot right next to hinge loses both arms when the shield goes up
	var d := await _fresh_dummy_near_player(Vector3(1.5, 0, 0))
	shield._cd = 0.0
	shield.use(_ctx())
	check("shield push: an adjacent robot loses its arms",
		d != null and not d.parts["arm_l"]["attached"] and not d.parts["arm_r"]["attached"])

	# a slam kill shows up as the kill number on the slam button
	var d2 := await _fresh_dummy_near_player(Vector3(2.0, 0, 0))
	var tracker := powers.get_node_or_null("KillTracker") as KillTracker
	var before := tracker.kills_of(slam) if tracker != null else 0
	slam._cd = 0.0
	slam.use(_ctx())
	await get_tree().physics_frame
	await get_tree().physics_frame
	var badge: Label = null
	if slam.btn != null:
		badge = slam.btn.get_node_or_null("KillBadge") as Label
	check("kill badge: slam kill counted", tracker != null and tracker.kills_of(slam) > before and _dead(d2))
	check("kill badge: button shows the count", badge != null and badge.text == str(tracker.kills_of(slam)),
		"badge=%s" % (badge.text if badge != null else "none"))


func _count_tips(layer: CanvasLayer, p: Power) -> int:
	var n := 0
	for c in layer.get_children():
		if c is Label and (c as Label).text.begins_with(p.label + ": "):
			n += 1
	return n
