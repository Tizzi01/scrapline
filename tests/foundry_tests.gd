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

	_test_level_is_foundry()
	_test_props_are_there()
	_test_pools_have_burn()
	_test_less_junk_than_junkyard()
	await _test_props_dont_overlap()
	await _test_pool_burns_hinge()
	await _test_no_burn_outside()
	await _test_pool_spits_bits()
	_test_out_dir_points_away()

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

	for c in level.get_node("Furnaces").get_children():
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
