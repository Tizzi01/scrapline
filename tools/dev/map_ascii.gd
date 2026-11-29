extends SceneTree
# Dev: prints the yard as text, '#' blocked, '.' open, 'o' pocket, 'S' spawn, plus the open share.
# Godot --headless --path . --fixed-fps 60 -s res://tools/dev/map_ascii.gd.
const R := 0.38
const STEP := 0.5
var main: Node
var frames := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	var ch: JunkyardChapter = main.get_node("Junkyard")
	if not ch.is_built:
		return false
	frames += 1
	if frames < 10:
		return false

	# Player-sized cylinder query.
	var player: Node3D = main.get_node("Player")
	var space := (player as CollisionObject3D).get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CylinderShape3D.new()
	s.radius = R
	s.height = 1.4
	q.shape = s
	q.exclude = [(player as CollisionObject3D).get_rid()]

	# Which centre spots are free (rigid props, walls and enemies don't count).
	var hx := ch.arena_size.x * 0.5 - R
	var hz := ch.arena_size.y * 0.5 - R
	var nx := int(hx * 2.0 / STEP)
	var nz := int(hz * 2.0 / STEP)
	var free := {}
	for j in nz + 1:
		for i in nx + 1:
			q.transform = Transform3D(Basis(), Vector3(-hx + i * STEP, 0.8, -hz + j * STEP))
			var blocked := false
			for h in space.intersect_shape(q, 4):
				var c: Object = h["collider"]
				if (
					not (c is RigidBody3D) and (c as Node).name != "Walls"
					and not (c as Node).is_in_group("enemy")
				):
					blocked = true
			free[Vector2i(i, j)] = not blocked

	# Draw it, 'o' = free but boxed in on 3+ sides.
	var n_free := 0
	var lines := []
	for j in nz + 1:
		var line := ""
		for i in nx + 1:
			var k := Vector2i(i, j)
			var ch_s := "#"
			if free[k]:
				n_free += 1
				ch_s = "."
				var bd := 0
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					for r in range(1, 3):
						if not free.get(k + d * r, false):
							bd += 1
							break
				if bd >= 3:
					ch_s = "o"
			var x := -hx + i * STEP
			var z := -hz + j * STEP
			if absf(x - ch.spawn.x) < 0.26 and absf(z - ch.spawn.z) < 0.26:
				ch_s = "S"
			line += ch_s
		lines.append("%6.1f %s" % [-hz + j * STEP, line])

	print("\n".join(lines))
	print("narrow lane cells (fine grid): ", narrow_cells(space, q, hx, hz))
	print("open=%.1f%%" % (100.0 * n_free / free.size()))
	return true


# Free spots (0.25 m grid) not inside any 2 x 2 m all-free square = a lane under ~2.8 m wide.
func narrow_cells(
	space: PhysicsDirectSpaceState3D, q: PhysicsShapeQueryParameters3D, hx: float, hz: float
) -> String:
	var st := 0.25
	var nx := int(hx * 2.0 / st) + 1
	var nz := int(hz * 2.0 / st) + 1
	var f := PackedByteArray()
	f.resize(nx * nz)
	for j in nz:
		for i in nx:
			q.transform = Transform3D(Basis(), Vector3(-hx + i * st, 0.8, -hz + j * st))
			var ok := 1
			for h in space.intersect_shape(q, 4):
				var c: Object = h["collider"]
				if (
					not (c is RigidBody3D) and (c as Node).name != "Walls"
					and not (c as Node).is_in_group("enemy")
				):
					ok = 0
			f[j * nx + i] = ok

	var bad := LaneCheck.narrow(f, nx, nz, 9)
	var out := ""
	for k in bad:
		if out.length() < 4000:
			out += " (%.2f, %.2f)" % [-hx + (k % nx) * st, -hz + (k / nx) * st]
	return "%d%s" % [bad.size(), out]
