extends SceneTree
# Dev: runs Hinge east for a second, prints the katana tip height and the hand lift.
# Godot --headless --path . --fixed-fps 60 -s res://tools/dev/debug_tip.gd.
var main: Node
var f := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	if not main.get("boot_done"):
		return false
	f += 1
	var player: Player = main.get_node("Player")
	var hero: Node = player.get_node("ModelPivot").get("model")
	var sp: SwingPose = hero.get("swing_pose")

	# Start in the south-west corner, hold the stick east.
	if f == 1:
		player.teleport(Vector3(-9.5, 0, 9.0))
		player.use_override = true
		player.override_input = Vector2(1, 0)

	# Every 4 frames: tip height, then reset the min tracker.
	if f % 4 == 0:
		var sn: Node3D = hero.get("sword_node")
		var tipw := sn.global_transform * (sp.sword_axis_socket * float(hero.get("blade_len")))
		print("f=%d lift=%.3f min=%.3f node_tip_y=%.3f axis=%s" % [
			f, sp.tip_lift, sp.min_tip_y, tipw.y, sp.sword_axis_socket
		])
		sp.min_tip_y = 99.0
	return f > 70
