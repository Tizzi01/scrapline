extends SceneTree
# smoke run: loads main2 as the real main scene, fires every power twice, every combo, then a
# chaos round of random powers during a rush (free cooldowns on) and quits. Read the output for errors.
# run: "<godot console>" --headless --path . --fixed-fps 60 -s res://tests/powers_smoke.gd

var _main: Node = null
var _step := 0
var _wait := 0
var _powers: Array[Power] = []
var _bar: PowerBar = null
var _boot_frames := 0


func _initialize() -> void:
	change_scene_to_file("res://scenes/main2.tscn")


func _process(_delta: float) -> bool:
	if _main == null:
		_main = current_scene
		return false
	if _main.get("boot_done") != true:
		_boot_frames += 1
		if _boot_frames > 6000:
			print("SMOKE: boot never finished")
			quit(1)
		return false

	if _bar == null:
		_bar = _main.get_node("Powers") as PowerBar
		for c in _bar.get_children():
			if c is Power:
				_powers.append(c as Power)
		Power.free_cooldowns = true
		# never write smoke results into the real save file (user:// is shared with the game)
		(_bar.get_node("ComboSystem") as ComboSystem).keep_found = false
		(_bar.get_node("PowerTuning") as PowerTuning).keep_layout = false
		print("SMOKE: booted, %d powers" % _powers.size())
		_wait = 30
		return false

	# one step every 30 frames: spawn a ring of robots, then fire the next power
	_wait -= 1
	if _wait > 0:
		return false
	_wait = 30

	var tools := _bar.get_node("SandboxTools") as SandboxTools
	var singles := _powers.size() * 2

	# part 1: every power twice
	if _step < singles:
		if _step % 2 == 0:
			tools.spawn_ring()
		var p := _powers[(_step / 2) % _powers.size()]
		print("SMOKE: %s" % p.label)
		p.use(_bar._ctx)
		_step += 1
		return false

	# part 2: every combo (pairs, then three-in-a-row), each part fired back to back
	var combo_keys := ComboSystem.COMBOS.keys() + ComboSystem.TRIPLES.keys()
	var c := _step - singles
	if c < combo_keys.size():
		tools.spawn_ring()
		var key := String(combo_keys[c])
		var name: String = ComboSystem.COMBOS.get(key, ComboSystem.TRIPLES.get(key, "?"))
		print("SMOKE: combo %s" % name)
		for part in key.split("+"):
			(_bar.get_node(part) as Power).use(_bar._ctx)
		_step += 1
		_wait = 60   # Iron Maiden waits for the pull, give it time
		return false

	# part 3: chaos, a random power every few frames while rush keeps robots coming (fixed seed,
	# so a failure can be replayed); catches crashes from powers overlapping in odd orders
	var chaos_steps := 120
	var k := _step - singles - combo_keys.size()
	if k == 0:
		# SMOKE_SEED=... in the environment tries a different chaos order (default 1234)
		var env_seed := OS.get_environment("SMOKE_SEED")
		var chaos_seed := int(env_seed) if env_seed != "" else 1234
		seed(chaos_seed)
		print("SMOKE: chaos seed %d" % chaos_seed)
		(_bar.get_node("RushMode") as RushMode).keep_best = false
		(_bar.get_node("RushMode") as RushMode).start()
		print("SMOKE: chaos round")
	if k < chaos_steps:
		_powers[randi() % _powers.size()].use(_bar._ctx)
		_step += 1
		_wait = 10
		return false

	Power.free_cooldowns = false
	var combos := _bar.get_node("ComboSystem") as ComboSystem
	# landed can be more than the number of combos: the chaos round lands some by chance
	print("SMOKE: done, all %d combos tried, %d landed in total, chaos fired %d powers" % [combo_keys.size(), combos.combos_fired, chaos_steps])
	quit(0)
	return true
