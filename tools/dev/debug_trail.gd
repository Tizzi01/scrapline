extends SceneTree
# Dev: draws one stroke and prints what the blade trail mesh holds each frame.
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
	var vp := root.get_visible_rect().size
	var p0 := Vector2(vp.x * 0.75, vp.y * 0.55)
	if f == 2:
		sl.press(p0)

	# Drag up-left, dump the trail mesh each frame.
	if f > 2 and f < 20:
		sl.drag(p0 + Vector2(-40.0 * f, -10.0 * f))
		var im := sl.trail.am
		var n := im.get_surface_count()
		var verts := 0
		if n > 0:
			verts = (im.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		print("f=%d state=%d samples=%d surfaces=%d verts=%d visible=%s aabb=%s" % [
			f, sl.state, sl.trail.samples.size(), n, verts, sl.trail.is_visible_in_tree(), im.get_aabb()
		])
	return f > 22
