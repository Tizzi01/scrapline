class_name CyborgDummy
extends CharacterBody3D
## The placeholder enemy: a cartoony CYBORG TRAINING DUMMY on a spring pole. It stands still (or.
## Walks slowly when `walking` is on, the debug WALKER). Detachable parts: both arms, the antenna and.
## The cable tail come off on their own; a cut through the body is a KILL (the head, the body and.
## Every part still attached fly off). Cut parts become physics debris that tumble, then sink.
## Glowing green goo splashes out (GooFx). Built from primitives in code (one mesh per part, the.
## Shared toon material and outline). Colours: themes/junkyard.tres (dummy_body, dummy_metal,.
## Dummy_paint, goo). Tuning: settings/dummy.tres, settings/slash.tres.
## The model faces +Z (toward the bottom of the screen at spawn).

signal part_cut(part: String)
signal destroyed

@export var settings: DummySettings
@export var walking := false

const LAYER_ENEMY := 4       ## Physics layer 3.
const LAYER_DEBRIS := 16     ## Physics layer 5.

## Part to {node: Node3D, hit: Vector2 (local xz), r: float, kill: bool, attached: bool, socket: Vector3}.
var parts := {}
var alive := true
var model: Node3D
var torso: Node3D
var head: Node3D
var goo: GooFx
var slash: SlashSettings
var debris_root: Node3D
var _meshes: Array[MeshInstance3D] = []
var _stumps := {}            ## Part to stump cap MeshInstance3D (hidden until the part is cut).
var _wobble := Vector2.ZERO  ## Torso tilt (x, z) spring.
var _wobble_v := Vector2.ZERO
var _walk_t := 0.0
var _target := Vector3.ZERO
var _stuck := 0.0
var _rng := RandomNumberGenerator.new()
static var _flash_mat: StandardMaterial3D
static var _glow_mat: StandardMaterial3D


var _power := 1.0   ## Impact strength of the cut being applied.


func _ready() -> void:
	if settings == null:
		settings = load("res://settings/dummy.tres") as DummySettings
	add_to_group("enemy")
	collision_layer = LAYER_ENEMY
	collision_mask = 1
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_rng.randomize()
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.4 * settings.size
	cyl.height = 1.5 * settings.size
	cs.shape = cyl
	cs.position.y = 0.05 + cyl.height * 0.5
	add_child(cs)
	_build()
	_target = global_position


static func glow_material() -> StandardMaterial3D:
	if _glow_mat == null:
		var th := JunkTheme.get_default()
		_glow_mat = StandardMaterial3D.new()
		_glow_mat.albedo_color = th.goo
		_glow_mat.emission_enabled = true
		_glow_mat.emission = th.goo
		_glow_mat.emission_energy_multiplier = th.goo_glow
		_glow_mat.roughness = 0.3
	return _glow_mat


static func flash_material() -> StandardMaterial3D:
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.albedo_color = Color(1, 1, 1, 0.85)
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return _flash_mat


# ---------------------------------------------------------------- model

func _kit() -> MeshKit:
	var k := MeshKit.new(_rng, JunkTheme.get_default())
	k.ao_h = 0.0
	k.face_jitter = 0.03
	return k


func _mesh(parent: Node3D, kit: MeshKit, nm: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = kit.commit()
	mi.material_override = Looks.solid()
	parent.add_child(mi)
	_meshes.append(mi)
	return mi


func _glow(parent: Node3D, m: PrimitiveMesh, xf: Transform3D, nm: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.transform = xf
	mi.material_override = glow_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _pivot(parent: Node3D, nm: String, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.position = at
	parent.add_child(n)
	return n


func _build() -> void:
	var th := JunkTheme.get_default()
	var body := th.dummy_body
	var metal := th.dummy_metal
	var paint := th.dummy_paint
	model = Node3D.new()
	model.name = "Model"
	model.scale = Vector3.ONE * settings.size
	add_child(model)
	# Weighted base and spring pole (stays on the ground).
	var base := _kit()
	base.ao_h = 0.25
	base.cyl(0.44, 0.38, 0.2, 14, MeshKit.xf(Vector3(0, 0.1, 0)), paint)
	base.cyl(0.3, 0.26, 0.08, 12, MeshKit.xf(Vector3(0, 0.24, 0)), metal)
	for i in 4:
		base.cyl(0.11, 0.11, 0.05, 8, MeshKit.xf(Vector3(0, 0.31 + i * 0.07, 0)), metal.lightened(0.15) if i % 2 == 0 else metal)
	_mesh(model, base, "Base")
	# Torso (pivot on the spring, wobbles when hit).
	torso = _pivot(model, "Torso", Vector3(0, 0.56, 0))
	var tk := _kit()
	tk.cyl(0.33, 0.39, 0.6, 14, MeshKit.xf(Vector3(0, 0.3, 0)), body)
	tk.cyl(0.395, 0.395, 0.1, 14, MeshKit.xf(Vector3(0, 0.42, 0)), paint)
	tk.cyl(0.34, 0.25, 0.1, 14, MeshKit.xf(Vector3(0, 0.64, 0)), metal)
	tk.box(Vector3(0.1, 0.16, 0.1), MeshKit.xf(Vector3(0, 0.72, 0)), metal)
	# Back hatch with bolts (reads from above).
	tk.box(Vector3(0.36, 0.26, 0.06), MeshKit.xf(Vector3(0, 0.3, -0.36)), metal)
	_mesh(torso, tk, "TorsoMesh")
	_glow(torso, _disc(0.15, 0.04), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.22, 0.36)), "Belly")
	parts["torso"] = {"node": torso, "hit": Vector2(0, 0), "r": 0.4, "kill": true, "attached": true, "socket": Vector3(0, 0.56, 0)}
	# Head.
	head = _pivot(torso, "Head", Vector3(0, 0.78, 0))
	var hk := _kit()
	var sph := SphereMesh.new()
	sph.radius = 0.27
	sph.height = 0.5
	sph.radial_segments = 14
	sph.rings = 7
	hk.prim(sph, MeshKit.xf(Vector3(0, 0.22, 0)), body)
	hk.box(Vector3(0.36, 0.1, 0.22), MeshKit.xf(Vector3(0, 0.05, 0.1)), metal)          # Jaw.
	hk.cyl(0.07, 0.07, 0.1, 8, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.27, 0.22, 0)), metal)   # Ear bolts.
	hk.cyl(0.07, 0.07, 0.1, 8, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(-0.27, 0.22, 0)), metal)
	_mesh(head, hk, "HeadMesh")
	var eye := SphereMesh.new()
	eye.radius = 0.11
	eye.height = 0.12
	eye.radial_segments = 12
	eye.rings = 4
	_glow(head, eye, Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.6)), Vector3(0.0, 0.25, 0.22)), "Eye")
	parts["head"] = {"node": head, "hit": Vector2(0, 0.05), "r": 0.3, "kill": true, "attached": true, "socket": Vector3(0, 1.34, 0)}
	# Antenna (leans back and to the right, so it pokes out past the head when seen from above).
	var ant := _pivot(head, "Antenna", Vector3(0.06, 0.44, -0.04))
	ant.rotation = Vector3(deg_to_rad(-48), 0, deg_to_rad(-30))
	var ak := _kit()
	ak.cyl(0.025, 0.02, 0.5, 6, MeshKit.xf(Vector3(0, 0.25, 0)), metal)
	ak.cyl(0.05, 0.05, 0.05, 8, MeshKit.xf(Vector3(0, 0.03, 0)), metal)
	_mesh(ant, ak, "AntennaMesh")
	var bulb := SphereMesh.new()
	bulb.radius = 0.075
	bulb.height = 0.15
	bulb.radial_segments = 10
	bulb.rings = 5
	_glow(ant, bulb, Transform3D(Basis(), Vector3(0, 0.53, 0)), "Bulb")
	parts["antenna"] = {"node": ant, "hit": Vector2(0.31, -0.38), "r": 0.17, "kill": false, "attached": true, "socket": Vector3(0.06, 1.78, -0.04)}
	_stump(head, "antenna", Vector3(0.06, 0.44, -0.04), 0.05)
	# Arms: out to the sides, forearms bent forward (a training dummy's T pose, cartoon claws).
	for side in [-1.0, 1.0]:
		var nm := "arm_r" if side > 0 else "arm_l"
		var sh := _pivot(torso, "Arm" + ("R" if side > 0 else "L"), Vector3(0.38 * side, 0.5, 0))
		var arm := _kit()
		var rb := Basis(Vector3.FORWARD, -PI * 0.5 * side)     # Cylinders along +-X.
		arm.prim(_ball(0.1), MeshKit.xf(Vector3.ZERO), metal)
		arm.cyl(0.075, 0.065, 0.36, 8, Transform3D(rb, Vector3(0.2 * side, 0, 0)), body)
		arm.prim(_ball(0.085), MeshKit.xf(Vector3(0.4 * side, 0, 0)), metal)
		var fb := Basis(Vector3.UP, -0.75 * side) * rb
		arm.cyl(0.065, 0.055, 0.32, 8, Transform3D(fb, Vector3(0.4 * side, 0, 0) + Basis(Vector3.UP, -0.75 * side) * Vector3(0.16 * side, 0, 0)), body)
		var hand := Vector3(0.4 * side, 0, 0) + Basis(Vector3.UP, -0.75 * side) * Vector3(0.34 * side, 0, 0)
		arm.box(Vector3(0.13, 0.1, 0.12), Transform3D(Basis(Vector3.UP, -0.75 * side), hand), paint)
		arm.box(Vector3(0.04, 0.04, 0.14), Transform3D(Basis(Vector3.UP, -0.75 * side), hand + Vector3(0.03 * side, 0.03, 0.1)), metal)
		arm.box(Vector3(0.04, 0.04, 0.14), Transform3D(Basis(Vector3.UP, -0.75 * side), hand + Vector3(0.03 * side, -0.03, 0.1)), metal)
		_mesh(sh, arm, "ArmMesh")
		parts[nm] = {"node": sh, "hit": Vector2(0.86 * side, 0.1), "r": 0.25, "kill": false, "attached": true, "socket": Vector3(0.38 * side, 1.06, 0)}
		_stump(torso, nm, Vector3(0.38 * side, 0.5, 0), 0.08)
	# Cable tail with a plug (behind, low, curling to the left).
	var tail := _pivot(torso, "Tail", Vector3(0, 0.12, -0.34))
	var tlk := _kit()
	var pts := [Vector3(0, 0, 0), Vector3(-0.05, -0.12, -0.18), Vector3(-0.14, -0.26, -0.33), Vector3(-0.24, -0.33, -0.48), Vector3(-0.3, -0.33, -0.6)]
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var mid := (a + b) * 0.5
		var dir := (b - a).normalized()
		var basis := Basis(_perp(dir), dir, _perp(dir).cross(dir)).orthonormalized()
		tlk.cyl(0.045, 0.04, (b - a).length() + 0.03, 6, Transform3D(basis, mid), metal if i % 2 == 0 else metal.darkened(0.25))
	tlk.box(Vector3(0.14, 0.1, 0.16), MeshKit.xf(Vector3(-0.32, -0.33, -0.66), Vector3(0, 20, 0)), paint)
	tlk.box(Vector3(0.025, 0.025, 0.08), MeshKit.xf(Vector3(-0.29, -0.31, -0.77), Vector3(0, 20, 0)), metal)
	tlk.box(Vector3(0.025, 0.025, 0.08), MeshKit.xf(Vector3(-0.36, -0.31, -0.75), Vector3(0, 20, 0)), metal)
	_mesh(tail, tlk, "TailMesh")
	parts["tail"] = {"node": tail, "hit": Vector2(-0.28, -0.88), "r": 0.2, "kill": false, "attached": true, "socket": Vector3(0, 0.68, -0.34)}
	_stump(torso, "tail", Vector3(0, 0.12, -0.34), 0.05)


func _perp(d: Vector3) -> Vector3:
	var p := d.cross(Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.RIGHT)
	return p.normalized()


func _ball(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 8
	s.rings = 4
	return s


func _disc(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 14
	c.rings = 0
	return c


## A glowing goo cap where a part was attached (shown when it is cut off).
func _stump(parent: Node3D, part: String, at: Vector3, r: float) -> void:
	var mi := _glow(parent, _ball(r * 1.3), Transform3D(Basis(), at), "Stump_" + part)
	mi.visible = false
	_stumps[part] = mi


# ---------------------------------------------------------------- hits

## Hit circle of a part in world xz (centre, radius).
func hit_circle(part: String) -> Array:
	var p: Dictionary = parts[part]
	var h: Vector2 = p["hit"]
	var w := global_transform * (Vector3(h.x, 0, h.y) * settings.size)
	return [Vector2(w.x, w.z), float(p["r"]) * settings.hit_scale * settings.size]


## The parts a swept blade area hits (world xz polygon: hilt then tip at the last frame, tip then.
## Hilt now). The body is checked last: if it is hit, it is a kill.
func parts_hit_by_poly(poly: PackedVector2Array) -> Array[String]:
	var out: Array[String] = []
	if not alive:
		return out
	for part in parts:
		if not parts[part]["attached"]:
			continue
		var c: Array = hit_circle(part)
		if _circle_poly(c[0], c[1], poly):
			out.append(part)
	return out


## The parts a capsule (segment a to b in world xz, radius r) touches (ONE FINGER dash).
func parts_hit_by_capsule(a: Vector2, b: Vector2, r: float) -> Array[String]:
	var out: Array[String] = []
	if not alive:
		return out
	for part in parts:
		if not parts[part]["attached"]:
			continue
		var c: Array = hit_circle(part)
		var q := Geometry2D.get_closest_point_to_segment(c[0], a, b)
		if q.distance_to(c[0]) <= r + float(c[1]):
			out.append(part)
	return out


static func _circle_poly(c: Vector2, r: float, poly: PackedVector2Array) -> bool:
	if poly.size() < 3:
		return false
	if Geometry2D.is_point_in_polygon(c, poly):
		return true
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		if Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) <= r:
			return true
	return false


## Apply a cut. `hits` from parts_hit_by_*; `dir` = flat world direction of the blade there.
## `power` = impact strength (1 = a normal hit; the Slasher scales it with the blade speed): parts.
## Fly harder, the goo splashes more, the body wobbles more.
## Returns "kill", "part" or "" (nothing new was cut).
func apply_cut(hits: Array[String], dir: Vector3, power := 1.0) -> String:
	if not alive or hits.is_empty():
		return ""
	var kill := false
	for h in hits:
		if parts[h]["kill"]:
			kill = true
	_power = clampf(power, 0.2, 2.5)
	if kill:
		_kill(dir)
		return "kill"
	for h in hits:
		_detach(h, dir, 1.0)
	_flash()
	_kick(dir, 0.6 * _power)
	return "part"


func _kill(dir: Vector3) -> void:
	alive = false
	# Everything still attached comes off: arms, tail, antenna (on the head), the head, the body.
	for p in ["arm_l", "arm_r", "tail"]:
		if parts[p]["attached"]:
			_detach(p, dir.rotated(Vector3.UP, _rng.randf_range(-0.8, 0.8)), 0.8)
	_detach("head", dir, 1.3, true)
	_detach("torso", dir, 0.7, true)
	_flash()
	if goo != null:
		goo.burst(global_position + Vector3(0, 1.0, 0) * settings.size, dir, 1.8 * sqrt(_power))
	collision_layer = 0
	destroyed.emit()
	# The base pops back into the ground.
	var tw := create_tween()
	tw.tween_interval(0.25)
	tw.tween_property(model, "scale", Vector3(settings.size * 1.15, settings.size * 0.6, settings.size * 1.15), 0.08)
	tw.tween_property(model, "scale", Vector3(0.01, 0.01, 0.01), 0.18)
	tw.tween_callback(queue_free)


## Cut one part off: it becomes a tumbling RigidBody3D, the stump glows, goo splashes.
func _detach(part: String, dir: Vector3, power: float, quiet := false) -> void:
	var p: Dictionary = parts[part]
	if not p["attached"]:
		return
	p["attached"] = false
	var node: Node3D = p["node"]
	var gx := node.global_transform
	var at := gx.origin
	var rb := RigidBody3D.new()
	rb.name = "Debris_" + part
	rb.collision_layer = LAYER_DEBRIS
	rb.collision_mask = 1
	rb.mass = 2.0
	rb.add_to_group("debris")
	var parent := debris_root if debris_root != null else get_parent()
	parent.add_child(rb)
	rb.global_transform = Transform3D(Basis(), at)
	node.get_parent().remove_child(node)
	rb.add_child(node)
	node.transform = Transform3D(gx.basis, Vector3.ZERO)
	# A box around the part's meshes.
	var box := AABB()
	var first := true
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.visible:
			continue
		var b := rb.global_transform.affine_inverse() * m.global_transform * m.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = (box.size * 0.8).max(Vector3.ONE * 0.08)
	cs.shape = bs
	cs.position = box.get_center()
	rb.add_child(cs)
	var fling := (slash.part_fling if slash != null else 4.5) * power * lerpf(1.0, _power, 0.6)
	var spin := slash.part_spin if slash != null else 11.0
	var d := Vector3(dir.x, 0, dir.z).normalized() if Vector3(dir.x, 0, dir.z).length() > 0.01 else Vector3.BACK
	var out := Vector3(at.x - global_position.x, 0, at.z - global_position.z)
	out = out.normalized() if out.length() > 0.05 else Vector3.ZERO
	rb.linear_velocity = (d * 0.75 + out * 0.45).normalized() * fling + Vector3.UP * fling * _rng.randf_range(0.55, 0.85)
	rb.angular_velocity = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized() * spin
	if _stumps.has(part):
		(_stumps[part] as Node3D).visible = true
	if goo != null and not quiet:
		goo.burst(at, d, sqrt(_power))
	elif goo != null:
		goo.burst(at, d, 0.6 * sqrt(_power))
	# Drip goo from the flying part for a moment (none on LOW quality).
	if goo != null and Quality.drip > 0:
		GooFx.drip(rb, 0.55)
	# A cap on flying / lying parts (QUALITY): the oldest go first.
	if debris_root != null:
		var n := debris_root.get_child_count()
		for i in maxi(0, n - Quality.max_debris):
			var old := debris_root.get_child(i)
			if old != rb and not old.is_queued_for_deletion():
				old.queue_free()
	var life := slash.debris_life if slash != null else 5.0
	var tw := rb.create_tween()
	tw.tween_interval(life)
	tw.tween_property(node, "scale", Vector3.ONE * 0.01, 0.4)
	tw.tween_callback(rb.queue_free)
	part_cut.emit(part)


func _flash() -> void:
	var t := slash.flash_time if slash != null else 0.09
	if t <= 0.0:
		return
	var live: Array[MeshInstance3D] = []
	for m in _meshes:
		if is_instance_valid(m):
			m.material_overlay = flash_material()
			live.append(m)
	get_tree().create_timer(t, true, false, true).timeout.connect(func() -> void:
		for m in live:
			if is_instance_valid(m):
				m.material_overlay = null)


## Spring wobble on the pole (a hit pushes the body along the blade).
func _kick(dir: Vector3, k: float) -> void:
	_wobble_v += Vector2(dir.z, -dir.x) * 9.0 * k


func attached_count() -> int:
	var n := 0
	for p in parts:
		if parts[p]["attached"]:
			n += 1
	return n


# ---------------------------------------------------------------- life

func _physics_process(delta: float) -> void:
	if not alive:
		return
	# Wobble spring on the pole.
	var acc := -_wobble * 120.0 - _wobble_v * 9.0
	_wobble_v += acc * delta
	_wobble += _wobble_v * delta
	torso.rotation = Vector3(_wobble.x, 0, _wobble.y)
	if walking:
		_walk(delta)
	else:
		velocity = Vector3.ZERO


func _walk(delta: float) -> void:
	var to := _target - global_position
	to.y = 0
	if to.length() < 0.4 or _stuck > 1.2:
		_target = _pick_target()
		_stuck = 0.0
	var dir := to.normalized()
	velocity = dir * settings.walk_speed
	var before := global_position
	move_and_slide()
	position.y = 0.0
	if global_position.distance_to(before) < settings.walk_speed * delta * 0.3:
		_stuck += delta
	if dir.length() > 0.1:
		var want := atan2(dir.x, dir.z)
		rotation.y = lerp_angle(rotation.y, want, 1.0 - exp(-5.0 * delta))
	_walk_t += delta * 7.0
	model.position.y = absf(sin(_walk_t)) * 0.06
	for side in [["arm_l", 1.0], ["arm_r", -1.0]]:
		if parts[side[0]]["attached"]:
			(parts[side[0]]["node"] as Node3D).rotation.y = sin(_walk_t) * 0.35 * float(side[1])
	if parts["tail"]["attached"]:
		(parts["tail"]["node"] as Node3D).rotation.y = sin(_walk_t * 0.5) * 0.4


func _pick_target() -> Vector3:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.7
	q.shape = s
	q.collision_mask = 1
	for i in 20:
		var p := Vector3(_rng.randf_range(-8.0, 8.0), 0.0, _rng.randf_range(-9.0, 9.0))
		q.transform = Transform3D(Basis(), p + Vector3(0, 0.8, 0))
		if space.intersect_shape(q, 1).is_empty():
			return p
	return global_position


## Pop in (scale bounce) when spawned.
func pop_in() -> void:
	model.scale = Vector3(0.2, 0.2, 0.2) * settings.size
	var tw := create_tween()
	tw.tween_property(model, "scale", Vector3.ONE * settings.size * 1.12, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(model, "scale", Vector3.ONE * settings.size, 0.1)
