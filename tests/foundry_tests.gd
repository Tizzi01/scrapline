extends Node
# tests for the foundry level in main3: furnaces, molten pools, ingots
# run: open tests/foundry_tests.tscn and press f6, or the 4.7.2 exe with this scene
# main3 has no powers, so nothing here can write a save file

var passed := 0
var failed := 0
var main: Node
var player: Player
var level: Node


func _ready() -> void:
	Progress.save_enabled = false   # the level now has progression, never touch the real save
	Player.ensure_actions()
	main = load("res://scenes/main3.tscn").instantiate()
	add_child(main)
	player = main.get_node("Player")
	level = main.get_node("Junkyard")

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

	# vents go off on their own timers, park them so they only fire when a test says so
	for v in _vents():
		v.every = 1000.0
		v.state = SteamVent.State.IDLE

	_test_level_is_foundry()
	_test_props_are_there()
	_test_pools_have_burn()
	_test_less_junk_than_junkyard()
	await _test_props_dont_overlap()
	await _test_pool_burns_hinge()
	await _test_no_burn_outside()
	await _test_pool_spits_bits()
	_test_out_dir_points_away()
	_test_machines_are_there()
	await _test_vent_cycles()
	await _test_vent_throws_bits()
	await _test_vent_shoves_hinge()
	await _test_belt_carries_bits()
	await _test_belt_carries_hinge()
	await _test_stopped_belt_holds_still()
	_test_gauges_are_there()
	await _test_gauge_rests_low()
	await _test_gauge_climbs_in_warn()
	await _test_gauge_shakes_in_warn()
	await _test_gauge_pins_then_drops()
	_test_hook_is_there()
	await _test_hook_throws_hinge()

	print("FOUNDRY: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func check(label: String, ok: bool, detail := "") -> void:
	if ok:
		passed += 1
		print("PASS  %s" % label)
	else:
		failed += 1
		print("FAIL  %s  %s" % [label, detail])


func _pools() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for c in level.get_node("Furnaces").get_children():
		if c.has_node("Burn"):
			out.append(c)
	return out


func _health() -> HingeHealth:
	var health := player.get_node_or_null("HingeHealth") as HingeHealth
	if health == null:
		# AttackDirector skips the hearts inside tests, so add them the same way it does
		health = HingeHealth.new()
		health.name = "HingeHealth"
		health.settings = load("res://settings/attack.tres") as AttackSettings
		player.add_child(health)
	return health


# the level node keeps the junkyard name, but it should be the foundry scene
func _test_level_is_foundry() -> void:
	check("foundry: main3 loads the foundry scene",
		level.scene_file_path == "res://scenes/chapters/foundry.tscn", level.scene_file_path)


func _test_props_are_there() -> void:
	var furnaces := 0
	var ingots := 0
	for c in level.get_node("Furnaces").get_children():
		if c.scene_file_path.ends_with("furnace.tscn"):
			furnaces += 1
		elif c.scene_file_path.ends_with("ingot_stack.tscn"):
			ingots += 1

	check("foundry: two furnaces", furnaces == 2, str(furnaces))
	check("foundry: two molten pools", _pools().size() == 2, str(_pools().size()))
	check("foundry: five ingot stacks", ingots == 5, str(ingots))


func _test_pools_have_burn() -> void:
	for p in _pools():
		check("foundry: %s burns" % p.name, p.get_node("Burn") is MoltenHurt)


# the foundry swaps some cars and tyres for ingots, so it holds less of them
func _test_less_junk_than_junkyard() -> void:
	var yard := _count_in_file("res://scenes/chapters/junkyard.tscn")
	var foundry := _count_in_file("res://scenes/chapters/foundry.tscn")

	check("foundry: fewer tyre stacks than the junkyard",
		foundry["tyres"] < yard["tyres"], "%d vs %d" % [foundry["tyres"], yard["tyres"]])
	check("foundry: fewer cars than the junkyard",
		foundry["cars"] < yard["cars"], "%d vs %d" % [foundry["cars"], yard["cars"]])


# counts prop instances straight from the saved scene, no level build needed
func _count_in_file(path: String) -> Dictionary:
	var state := (load(path) as PackedScene).get_state()
	var out := {"tyres": 0, "cars": 0}

	for i in state.get_node_count():
		var inst := state.get_node_instance(i)
		if inst == null:
			continue
		if inst.resource_path.ends_with("tire_stack.tscn"):
			out["tyres"] += 1
		elif inst.resource_path.ends_with("car_shell.tscn"):
			out["cars"] += 1
	return out


# nothing new may sit inside the old junk
func _test_props_dont_overlap() -> void:
	await get_tree().physics_frame
	var space := player.get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.6

	var placed: Array = level.get_node("Furnaces").get_children()
	placed.append_array(level.get_node("Machines").get_children())

	for c in placed:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = ball
		q.transform = Transform3D(Basis(), (c as Node3D).global_position + Vector3.UP * 0.7)

		var hits := space.intersect_shape(q, 8)
		var junk := []
		for h in hits:
			var body: Node = h["collider"]
			if not c.is_ancestor_of(body) and body != c and _under_props(body):
				junk.append(body.get_parent().name)
		check("foundry: %s sits clear of other props" % c.name, junk.is_empty(), str(junk))


func _under_props(n: Node) -> bool:
	var props := level.get_node("Props")
	return props.is_ancestor_of(n)


func _test_pool_burns_hinge() -> void:
	var health := _health()
	await get_tree().physics_frame
	var pool := _pools()[0]

	health.hp = health.settings.max_hp
	health.invuln = 0.0
	player.global_position = pool.global_position + Vector3(0.3, 0.0, 0.0)

	for i in 4:
		await get_tree().physics_frame

	check("molten: walking in costs a heart", health.hp == health.settings.max_hp - 1,
		"hp %d" % health.hp)
	check("molten: the burn gives invuln", health.invuln > 0.0)

	# get him out and let the knockback finish
	player.global_position = level.get_node("Spawns/PlayerSpawn").global_position
	for i in 20:
		await get_tree().physics_frame


func _test_no_burn_outside() -> void:
	var health := _health()
	health.hp = health.settings.max_hp
	health.invuln = 0.0

	for i in 6:
		await get_tree().physics_frame

	check("molten: no burn away from the pools", health.hp == health.settings.max_hp,
		"hp %d" % health.hp)


# a cut robot bit that lands in the pool gets tossed back up
func _test_pool_spits_bits() -> void:
	var pool := _pools()[0]
	var bit := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.15
	shape.shape = ball
	bit.add_child(shape)
	main.add_child(bit)
	bit.global_position = pool.global_position + Vector3(0.2, 0.3, 0.0)

	var top := 0.0
	for i in 30:
		await get_tree().physics_frame
		top = maxf(top, bit.linear_velocity.y)

	check("molten: a bit in the pool gets spat up", top > 2.0, "top speed %.2f" % top)
	bit.queue_free()


func _test_out_dir_points_away() -> void:
	var burn := _pools()[0].get_node("Burn") as MoltenHurt
	var at := burn.global_position + Vector3(2.0, 1.0, 0.0)
	var d := burn.out_dir(at)
	check("molten: knockback points away from the middle", d.is_equal_approx(Vector3.RIGHT), str(d))


func _vents() -> Array[SteamVent]:
	var out: Array[SteamVent] = []
	for c in level.get_node("Machines").get_children():
		if c is SteamVent:
			out.append(c)
	return out


func _belts() -> Array[ConveyorBelt]:
	var out: Array[ConveyorBelt] = []
	for c in level.get_node("Machines").get_children():
		if c is ConveyorBelt:
			out.append(c)
	return out


# a small box, like a cut robot part (a box so it slides instead of rolling)
func _make_bit(at: Vector3) -> RigidBody3D:
	var bit := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.25, 0.25, 0.25)
	shape.shape = box
	bit.add_child(shape)
	main.add_child(bit)
	bit.global_position = at
	return bit


func _park_hinge() -> void:
	player.global_position = level.get_node("Spawns/PlayerSpawn").global_position
	for i in 20:
		await get_tree().physics_frame


func _test_machines_are_there() -> void:
	check("machines: three steam vents", _vents().size() == 3, str(_vents().size()))
	check("machines: one conveyor belt", _belts().size() == 1, str(_belts().size()))


func _hooks() -> Array[CraneHook]:
	var out: Array[CraneHook] = []
	for c in level.get_node("Machines").get_children():
		if c is CraneHook:
			out.append(c)
	return out


# one crane hook swings over the lane north of the spawn, baked into the yard look
func _test_hook_is_there() -> void:
	var hooks := _hooks()
	check("hook: one crane hook in the foundry", hooks.size() == 1, str(hooks.size()))
	if hooks.is_empty():
		return
	var h := hooks[0]
	check("hook: it is baked like the other props", h.body != null and h.mesh_instance != null)
	var spawn: Vector3 = level.spawn
	var d := Vector2(h.global_position.x - spawn.x, h.global_position.z - spawn.z).length()
	check("hook: it hangs a few steps from the spawn", d > 2.0 and d < 6.0, "%.2f away" % d)


# walk under it and it throws hinge, no heart lost
func _test_hook_throws_hinge() -> void:
	var hooks := _hooks()
	if hooks.is_empty():
		return
	var h := hooks[0]
	var health := _health()
	health.hp = health.settings.max_hp
	health.invuln = 0.0
	var caught := [0]
	h.caught.connect(func(_b: Node3D) -> void: caught[0] += 1)

	var start := h.global_position
	player.global_position = start
	for i in 240:
		await get_tree().physics_frame
		if caught[0] > 0:
			break
	for i in 12:
		await get_tree().physics_frame
	var d := Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
	check("hook: it catches hinge under it", caught[0] > 0)
	check("hook: hinge gets thrown along the swing", d > 1.0, "moved %.2f" % d)
	check("hook: the throw costs no heart", health.hp == health.settings.max_hp, "hp %d" % health.hp)
	await _park_hinge()


# warn first, then blast, all on its own timer
func _test_vent_cycles() -> void:
	var v := _vents()[0]
	var fired := [false]
	var saw_warn := [false]
	v.blasted.connect(func(_at: Vector3) -> void: fired[0] = true)

	v.every = 0.2
	v.warn_time = 0.15
	for i in 40:
		await get_tree().physics_frame
		if v.state == SteamVent.State.WARN:
			saw_warn[0] = true
		if fired[0]:
			break

	check("vent: hisses before it blasts", saw_warn[0])
	check("vent: blasts on its own timer", fired[0])
	v.every = 1000.0


func _test_vent_throws_bits() -> void:
	var v := _vents()[1]
	var bit := _make_bit(v.global_position + Vector3(0.1, 0.3, 0.0))
	for i in 5:
		await get_tree().physics_frame

	v.fire()
	var top := 0.0
	for i in 20:
		await get_tree().physics_frame
		top = maxf(top, bit.linear_velocity.y)

	check("vent: a loose bit gets thrown up", top > 3.0, "top speed %.2f" % top)
	bit.queue_free()


func _test_vent_shoves_hinge() -> void:
	var v := _vents()[2]
	var health := _health()
	health.hp = health.settings.max_hp
	health.invuln = 0.0

	player.global_position = v.global_position + Vector3(0.25, 0.0, 0.0)
	for i in 3:
		await get_tree().physics_frame

	v.fire()
	for i in 20:
		await get_tree().physics_frame

	var d := Vector2(player.global_position.x - v.global_position.x,
		player.global_position.z - v.global_position.z).length()
	check("vent: hinge gets shoved off the grate", d > 1.0, "now %.2f from the middle" % d)
	check("vent: plain steam does not cost a heart", health.hp == health.settings.max_hp,
		"hp %d" % health.hp)
	await _park_hinge()


func _test_belt_carries_bits() -> void:
	var belt := _belts()[0]
	var dir := belt.push().normalized()
	var bit := _make_bit(belt.global_position + Vector3(0.0, 0.2, 0.0))
	var start := bit.global_position

	for i in 60:
		await get_tree().physics_frame

	var moved := (bit.global_position - start).dot(dir)
	check("belt: a loose bit rides along", moved > 0.5, "moved %.2f" % moved)
	bit.queue_free()


func _test_belt_carries_hinge() -> void:
	var belt := _belts()[0]
	var dir := belt.push().normalized()
	player.global_position = belt.global_position
	await get_tree().physics_frame
	var start := player.global_position

	for i in 30:
		await get_tree().physics_frame

	var moved := (player.global_position - start).dot(dir)
	check("belt: hinge gets carried", moved > 0.4, "moved %.2f" % moved)
	await _park_hinge()


func _test_stopped_belt_holds_still() -> void:
	var belt := _belts()[0]
	belt.set_running(false)
	player.global_position = belt.global_position
	await get_tree().physics_frame
	var start := player.global_position

	for i in 30:
		await get_tree().physics_frame

	var moved := player.global_position.distance_to(start)
	check("belt: a stopped belt carries nothing", moved < 0.05, "moved %.2f" % moved)
	belt.set_running(true)
	await _park_hinge()


func _gauges() -> Array[PressureGauge]:
	var out: Array[PressureGauge] = []
	for c in level.get_node("Machines").get_children():
		if c is PressureGauge:
			out.append(c)
	return out


# one dial per vent, each one wired to its own vent
func _test_gauges_are_there() -> void:
	var gauges := _gauges()
	check("gauge: three gauges", gauges.size() == 3, str(gauges.size()))

	var seen := {}
	for g in gauges:
		if g.vent() != null:
			seen[g.vent()] = true
	check("gauge: every vent has its own dial", seen.size() == _vents().size(), str(seen.size()))

	for g in gauges:
		if g.vent() == null:
			continue
		var d := g.global_position.distance_to(g.vent().global_position)
		check("gauge: %s stands next to its vent" % g.name, d > 0.8 and d < 2.0, "%.2f away" % d)


func _test_gauge_rests_low() -> void:
	var g := _gauges()[0]
	g.vent().state = SteamVent.State.IDLE
	for i in 30:
		await get_tree().process_frame

	check("gauge: needle rests low when the vent is quiet", absf(g.pressure - g.rest) < 0.05,
		"pressure %.2f" % g.pressure)


func _test_gauge_climbs_in_warn() -> void:
	var g := _gauges()[0]
	var v := g.vent()
	v.warn_time = 1.0
	v.state = SteamVent.State.WARN
	v._t = 0.0

	var early := 0.0
	var late := 0.0
	for i in 20:
		await get_tree().physics_frame
		if i == 5:
			early = g.pressure
	late = g.pressure

	check("gauge: needle climbs during the hiss", late > early + 0.1,
		"early %.2f late %.2f" % [early, late])
	check("gauge: needle reads the hiss progress", late > 0.3, "pressure %.2f" % late)
	v.state = SteamVent.State.IDLE


# the needle rattles: its angle keeps changing direction, not a smooth sweep
func _test_gauge_shakes_in_warn() -> void:
	var g := _gauges()[1]
	var v := g.vent()
	v.warn_time = 10.0
	v.state = SteamVent.State.WARN
	v._t = 8.0

	var needle := g.get_node("Needle") as Node3D
	var last := needle.rotation.z
	var last_step := 0.0
	var turns := 0
	for i in 30:
		await get_tree().process_frame
		var step := needle.rotation.z - last
		if signf(step) != signf(last_step) and absf(step) > 0.0005:
			turns += 1
		last_step = step
		last = needle.rotation.z

	check("gauge: needle shakes near the top of the hiss", turns >= 5, "%d direction changes" % turns)
	v.state = SteamVent.State.IDLE
	v.warn_time = 1.0


func _test_gauge_pins_then_drops() -> void:
	var g := _gauges()[2]
	var v := g.vent()
	v.blast_time = 0.7
	v.fire()
	for i in 6:
		await get_tree().physics_frame
	check("gauge: needle pins at the top in a blast", g.pressure >= 0.99, "pressure %.2f" % g.pressure)

	var lamp := g.get_node_or_null("Glow") as OmniLight3D
	check("gauge: the dial lamp is lit in a blast", lamp != null and lamp.light_energy > 0.5,
		"energy %.2f" % (lamp.light_energy if lamp != null else -1.0))

	# the blast ends on its own, then the needle sinks back
	for i in 120:
		await get_tree().physics_frame
	check("gauge: needle drops back after the blast", g.pressure < g.rest + 0.1,
		"pressure %.2f" % g.pressure)
	check("gauge: the dial lamp goes out again", lamp != null and lamp.light_energy < 0.1,
		"energy %.2f" % (lamp.light_energy if lamp != null else -1.0))
