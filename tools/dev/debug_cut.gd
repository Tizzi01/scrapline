extends SceneTree
# Dev: boots the game, cuts the dummy part by part, reports any non-finite transform (NaN hunt).
# Godot --headless --path . --fixed-fps 60 -s res://tools/dev/debug_cut.gd.
var main: Node
var f := 0
var stage := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


# Paths of every Node3D with a broken transform (capped).
func _bad(n: Node) -> String:
	var out := ""
	for c in n.find_children("*", "Node3D", true, false):
		var t := (c as Node3D).global_transform
		if not t.is_finite():
			out += " " + String(c.get_path())
			if out.length() > 400:
				break
	return out


func _process(_d: float) -> bool:
	if not main.get("boot_done"):
		return false
	f += 1
	var sp: DummySpawner = main.get("spawner")
	var d := sp.dummy

	# Frames 5 / 40 / 80: cut one part each.
	if f == 5 or f == 40 or f == 80:
		var part: String = ["arm_r", "antenna", "tail"][[5, 40, 80].find(f)]
		var hc: Array = d.hit_circle(part)
		var at: Vector2 = hc[0]
		var away := (at - Vector2(d.global_position.x, d.global_position.z)).normalized()
		var tip := at + away * 0.3
		var h := (
			d.parts_hit_by_capsule(tip, tip + away * 0.2, 0.12) if part != "arm_r"
			else d.parts_hit_by_capsule(at + Vector2(0, -0.5), at + Vector2(0, 0.5), 0.05)
		)
		print("cut ", part, " hits=", h, " res=", d.apply_cut(h, Vector3(away.x, 0, away.y)))

	var sl: Slasher = main.get("slasher")
	var player: Player = main.get_node("Player")
	var rig: CamRig = main.get_node("CamRig")

	# Frame 100+: walk up and do a real swing through it.
	if f == 100 and d != null:
		player.teleport(d.global_position + Vector3(0.3, 0, 2.0))
		rig.snap()
	if f == 106 and d != null:
		set_meta("a", rig.cam.unproject_position(d.global_position + Vector3(2.6, 0, 0.8)))
		set_meta("b", rig.cam.unproject_position(d.global_position + Vector3(-2.6, 0, 0.2)))
		sl.press(get_meta("a"))
	if f > 106 and f <= 131 and has_meta("a"):
		sl.drag((get_meta("a") as Vector2).lerp(get_meta("b"), float(f - 106) / 25.0))
		print("f=%d state=%d blade=%.2f kills=%d ts=%.2f body=%s" % [
			f, sl.state, sl.blade, sl.kills, Engine.time_scale,
			str(player.get_node("ModelPivot").get("model").get("swing_body_yaw"))
		])
	if f == 132:
		sl.release(Vector2.ZERO)

	# Stop on the first bad frame.
	var bad := _bad(main)
	if bad != "":
		print("frame ", f, " NON-FINITE:", bad)
		return true
	if f > 260:
		print("no NaN in 140 frames")
		return true
	return false
