extends SceneTree
# Dev: plays the ?demo=slash stroke headless, prints the trail state when it freezes.
var main: Node
var f := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	if not main.get("boot_done"):
		return false
	f += 1
	var sl: Slasher = main.get("slasher")
	if f == 2:
		main.call("_demo_slash")

	# Every 5 frames: trail dump.
	if f > 2 and f % 5 == 0:
		var am := sl.trail.am
		var ages := str(sl.trail.samples.map(func(s): return snappedf(float(s[2]), 0.001)).slice(0, 6))
		print("f=%d ts=%.4f state=%d cuts=%d samples=%d surfaces=%d life=%.2f vis=%s ages=%s" % [
			f, Engine.time_scale, sl.state, sl.cuts, sl.trail.samples.size(), am.get_surface_count(),
			sl.trail.life, sl.trail.is_visible_in_tree(), ages
		])
	return f > 120
