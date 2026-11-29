extends Node
# Dev: which subtree eats the process time?
# Godot --headless --path . --fixed-fps 60 res://tests/proc_probe.tscn.
var main: Node


# Average ms per frame over `frames` frames.
func _avg(frames: int) -> float:
	await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
	return float(Time.get_ticks_usec() - t0) / frames / 1000.0


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while not main.get("boot_done"):
		await get_tree().process_frame
	for i in 60:
		await get_tree().process_frame  # Let it settle.
	print("PROBE all on: %.2f ms" % await _avg(120))

	# Switch off each child of main in turn.
	var names := []
	for c in main.get_children():
		names.append(c)
	for c in names:
		var n := c as Node
		var old := n.process_mode
		n.process_mode = Node.PROCESS_MODE_DISABLED
		await get_tree().process_frame
		print("PROBE without %s (%s): %.2f ms" % [n.name, n.get_class(), await _avg(90)])
		n.process_mode = old

	# Deeper: the hero.
	var pv := main.get_node("Player/ModelPivot")
	var hero: Node = pv.get("model")
	for path in ["AnimationTree", "Rig"]:
		var n := hero.get_node_or_null(path)
		if n == null:
			continue
		var old := n.process_mode
		n.process_mode = Node.PROCESS_MODE_DISABLED
		await get_tree().process_frame
		print("PROBE without hero/%s: %.2f ms" % [path, await _avg(90)])
		n.process_mode = old
	get_tree().quit()
