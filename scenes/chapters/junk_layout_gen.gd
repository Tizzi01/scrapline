@tool
class_name JunkLayoutGen
extends RefCounted

# The "Regenerate layout" button: new props in Props, fences, ground and spawns stay.
# Follows the same rules the tests check (ARCHITECTURE.txt, MAP LAYOUT).

const PROPS_DIR := "res://props/"
const FENCE_GAP := 0.15   # Junk sits this far off the fence.
const TOUCH_GAP := 0.3    # "touching" neighbours.
const LANE := 3.2         # Min gap between pieces that don't touch.


static func regenerate(chapter: JunkyardChapter, seed_value: int) -> void:
	var root := chapter.get_tree().edited_scene_root if chapter.is_inside_tree() else null
	if root != chapter:
		push_warning("open scenes/chapters/junkyard.tscn itself to regenerate the layout")
		return

	var props := chapter.get_node_or_null("Props") as Node3D
	if props == null:
		return

	var rng := RandomNumberGenerator.new()
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()

	# Old props out.
	for c in props.get_children():
		props.remove_child(c)
		c.free()

	var gen := _Gen.new()
	gen.rng = rng
	gen.parent = props
	gen.owner = chapter
	gen.hx = chapter.arena_size.x * 0.5
	gen.hz = chapter.arena_size.y * 0.5

	# Keep the spawns clear.
	gen.block(chapter.marker_pos("PlayerSpawn", Vector3(0, 0, 4.5)), 3.5)
	gen.block(chapter.marker_pos("DummySpawn", Vector3(-1.2, 0, 0.6)), 3.0)

	gen.border()
	gen.islands()
	gen.middle()
	gen.poles()

	chapter.refresh()
	print("layout regenerated: %d props" % props.get_child_count())


class _Gen:
	var rng: RandomNumberGenerator
	var parent: Node3D
	var owner: Node
	var hx := 11.0
	var hz := 13.0
	var taken: Array = []   # [Vector2 centre, radius].
	var counts := {}


	func block(at: Vector3, r: float) -> void:
		taken.append([Vector2(at.x, at.z), r])


	func free_at(p: Vector2, r: float, gap: float) -> bool:
		for t in taken:
			var c: Vector2 = t[0]
			var tr: float = t[1]
			if p.distance_to(c) < r + tr + gap:
				return false
		return true


	# Next free name for a kind (Car1, Car2 ...).
	func next_name(kind: String) -> String:
		counts[kind] = int(counts.get(kind, 0)) + 1
		return "%s%d" % [kind, counts[kind]]


	func add(scene: String, node_name: String, at: Vector3, yaw_deg: float, values := {}) -> Node3D:
		var ps := load(PROPS_DIR + scene + ".tscn") as PackedScene
		var n := ps.instantiate() as Node3D
		n.name = node_name
		n.position = at
		n.rotation.y = deg_to_rad(yaw_deg)
		for k in values:
			n.set(k, values[k])
		parent.add_child(n)
		n.owner = owner
		return n


	# ---- along the fences

	# One random piece of big junk: [scene, name kind, width along the fence, depth, values, yaw add].
	func pick_border() -> Array:
		var roll := rng.randf()
		if roll < 0.12:
			var paints := [Color(0, 0, 0, 0), Color(0.46, 0.47, 0.36, 1), Color(0.56, 0.27, 0.21, 1)]
			var vals := {"rust": rng.randf_range(0.4, 0.8), "paint": paints[rng.randi() % 3]}
			return ["container", "Container", 6.0, 2.45, vals, 0.0]
		if roll < 0.32:
			return ["car_shell", "Car", 4.3, 2.0, {"flipped": rng.randf() < 0.2}, 90.0]
		if roll < 0.47:
			var r := rng.randf_range(1.2, 1.6)
			var vals := {"radius": r, "pieces": rng.randi_range(0, 2)}
			return ["scrap_pile", "Pile", r * 2.0, r * 2.0, vals, rng.randf_range(0, 360)]
		if roll < 0.62:
			return ["bale_stack", "Bales", 1.6, 1.6, {"count": rng.randi_range(1, 3)}, rng.randf_range(-8, 8)]
		if roll < 0.82:
			return ["tire_stack", "Tires", 0.95, 0.95, {"count": rng.randi_range(2, 5)}, 0.0]
		if roll < 0.92:
			return ["barrel", "Barrel", 0.75, 0.75, {}, 0.0]
		return ["crate", "CrateStack", 1.1, 1.1, {"stack": rng.randi_range(1, 2)}, rng.randf_range(-10, 10)]


	func border() -> void:
		# [fence line start, direction along it, inward normal, length, yaw].
		var sides := [
			[Vector2(-hx, -hz), Vector2.RIGHT, Vector2(0, 1), hx * 2.0, 0.0],      # North.
			[Vector2(-hx, hz), Vector2.RIGHT, Vector2(0, -1), hx * 2.0, 180.0],    # South.
			[Vector2(-hx, -hz), Vector2(0, 1), Vector2(1, 0), hz * 2.0, 90.0],     # West.
			[Vector2(hx, -hz), Vector2(0, 1), Vector2(-1, 0), hz * 2.0, -90.0],    # East.
		]
		for s in sides:
			_fill_side(s[0], s[1], s[2], s[3], s[4])


	func _fill_side(start: Vector2, along: Vector2, inward: Vector2, length: float, yaw: float) -> void:
		var t := 0.4
		while t < length - 0.4:
			var p := pick_border()
			var w: float = p[2]
			var d: float = p[3]
			if t + w > length - 0.3:
				break

			var mid := start + along * (t + w * 0.5) + inward * (FENCE_GAP + d * 0.5)
			var r := maxf(w, d) * 0.5
			if free_at(mid, r, 0.05):
				var kind: String = p[1]
				add(p[0], next_name(kind), Vector3(mid.x, 0, mid.y), yaw + float(p[5]), p[4])
				taken.append([mid, r])

			# Touch the next one, or leave a real lane.
			if rng.randf() < 0.55:
				t += w + TOUCH_GAP
			else:
				t += w + rng.randf_range(LANE, LANE + 2.5)


	# ---- islands + middle

	func _open_spot(r: float, area: Vector2, gap: float) -> Vector2:
		for i in 200:
			var p := Vector2(rng.randf_range(-area.x, area.x), rng.randf_range(-area.y, area.y))
			if free_at(p, r, gap):
				return p
		return Vector2.INF


	func islands() -> void:
		# A wreck and a scrap pile with drums, each with a 3 m lane all round.
		var a := _open_spot(2.2, Vector2(hx - 5.0, hz - 5.0), LANE)
		if a != Vector2.INF:
			add("car_shell", next_name("Car"), Vector3(a.x, 0, a.y), rng.randf_range(0, 360))
			taken.append([a, 2.2])

		var b := _open_spot(2.0, Vector2(hx - 5.0, hz - 5.0), LANE)
		if b != Vector2.INF:
			add("scrap_pile", "Island2Pile", Vector3(b.x, 0, b.y), rng.randf_range(0, 360), {"radius": 1.2})
			add("barrel", "Island2Drum", Vector3(b.x + 1.3, 0, b.y + 0.4), 0.0)
			add(
				"barrel", "Island2Tipped", Vector3(b.x - 0.6, 0, b.y + 1.3),
				rng.randf_range(0, 360), {"tipped": true}
			)
			taken.append([b, 2.0])


	func middle() -> void:
		# One low crate for cover.
		var c := _open_spot(0.6, Vector2(hx - 4.0, hz - 4.0), 2.0)
		if c != Vector2.INF:
			add("crate", "Crate_A", Vector3(c.x, 0, c.y), rng.randf_range(-20, 20))
			taken.append([c, 0.6])

		# Pushable drums and tyres.
		for i in 3:
			var p := _open_spot(0.4, Vector2(hx - 3.0, hz - 3.0), 1.5)
			if p != Vector2.INF:
				add("barrel", "BarrelPush%d" % (i + 1), Vector3(p.x, 0, p.y), 0.0, {"pushable": true})
				taken.append([p, 0.4])
		for i in 3:
			var p := _open_spot(0.5, Vector2(hx - 3.0, hz - 3.0), 1.5)
			if p != Vector2.INF:
				add(
					"tire_stack", "TirePush%d" % (i + 1), Vector3(p.x, 0, p.y), 0.0,
					{"count": 1, "pushable": true}
				)
				taken.append([p, 0.5])


	func poles() -> void:
		# A light pole near each corner, arm pointing into the yard.
		var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
		for k in corners.size():
			var cn: Vector2 = corners[k]
			for tries in 10:
				var px := cn.x * (hx - rng.randf_range(0.4, 3.0))
				var pz := cn.y * (hz - rng.randf_range(0.4, 3.0))
				var p := Vector2(px, pz)
				if free_at(p, 0.3, 0.1):
					var to_mid := -p
					var yaw := rad_to_deg(atan2(-to_mid.y, to_mid.x))
					add("light_pole", "Pole%d" % (k + 1), Vector3(p.x, 0, p.y), yaw)
					taken.append([p, 0.3])
					break
