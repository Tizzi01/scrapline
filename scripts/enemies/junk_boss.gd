class_name JunkBoss
extends Node3D
# junk boss, every limb is a pile of scrap

signal destroyed
signal enraged

@export var regrow_wait := 6.0
@export var pull_time := 0.7
@export var speed := 1.9
@export var swing_range := 3.6
@export var damage := 1
@export var bits_per_limb := 25

const LIMBS := ["Head", "ArmL", "ArmR", "LegL", "LegR"]
const HIT_R := {"Head": 0.9, "ArmL": 0.8, "ArmR": 0.8, "LegL": 0.7, "LegR": 0.7}

var alive := true
var breaks := 0
var _rage := 1.0
var player: Node3D
var health: HingeHealth
var limbs := {}
var _home := {}
var _loose := {}
var _regrow := {}
var _swing := 0.0
var _cool := 2.0
var _hit_done := false
var _bob := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("cuttable")
	player = get_node_or_null("../Player")
	if player != null:
		health = player.get_node_or_null("HingeHealth")
	for n in LIMBS:
		_scatter_bits(n)
		_grab(n)
	_paint($Body, false)
	$Scrap.visible = false
	_assemble()


func _grab(n: String) -> void:
	var limb := get_node(n) as Node3D
	var bits := []
	var homes := []
	for c in limb.get_children():
		if not (c is CSGShape3D): continue
		bits.append(c)
		homes.append(c.transform)
		_paint(c, c.name.begins_with("Eye"))
	limbs[n] = {"node": limb, "bits": bits, "on": true}
	_home[n] = homes


func _paint(c: CSGShape3D, glow: bool) -> void:
	var th := JunkTheme.get_default()
	var m := StandardMaterial3D.new()
	var picks := [th.rust, th.rust_light, th.steel, th.steel_dark, th.rust_dark]
	m.albedo_color = JunkTheme.vary(picks[_rng.randi() % picks.size()], _rng, 0.12, 0.02)
	if c.name == "Tyre": m.albedo_color = th.rubber
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 0.3
	if glow:
		m.albedo_color = th.accent
		m.emission_enabled = true
		m.emission = th.accent
		m.emission_energy_multiplier = 2.0
	m.next_pass = Looks.outline_mat()
	c.set("material", m)
	for k in c.get_children():
		if k is CSGShape3D: _paint(k, glow)


func blade_poly(poly: PackedVector2Array, dir: Vector3, _speed: float) -> void:
	if not alive: return
	for n in LIMBS:
		if not limbs[n]["on"]: continue
		var c := centre(n)
		if CyborgDummy._circle_poly(c, HIT_R[n], poly): _break(n, dir)

func blade_capsule(a: Vector2, b: Vector2, r: float, dir: Vector3, _speed: float) -> void:
	if not alive: return
	for n in LIMBS:
		if not limbs[n]["on"]: continue
		var c := centre(n)
		var q := Geometry2D.get_closest_point_to_segment(c, a, b)
		if q.distance_to(c) <= r + HIT_R[n]: _break(n, dir)


func centre(n: String) -> Vector2:
	var p := Vector3.ZERO
	var k := 0
	for b in limbs[n]["bits"]:
		if b.name.begins_with("Bit"): continue   # the scatter wobbles the middle
		p += b.global_position
		k += 1
	p /= maxf(1.0, k)
	return Vector2(p.x, p.z)


func _break(n: String, dir: Vector3) -> void:
	if n == "Head" and (limbs["ArmL"]["on"] or limbs["ArmR"]["on"]): return
	var limb: Dictionary = limbs[n]
	limb["on"] = false
	breaks += 1
	if breaks >= 3 and _rage < 1.4:
		_enrage()
	Wallet.add(3)   # a limb is worth a bit
	var at: Vector3 = limb["node"].global_position
	var d := Vector3(dir.x, 0, dir.z)
	d = d.normalized() if d.length() > 0.01 else Vector3.BACK
	var loose := []
	for b in limb["bits"]:
		loose.append(_drop(b, d))
	_loose[n] = loose
	Sfx.play_at(self, "cut", at)
	var j := _juice()
	if j != null:
		j.shake(0.35, 0.3)
		j.hitstop(45.0)
	if n == "Head": _die()
	else: _regrow[n] = regrow_wait


func _drop(b: CSGShape3D, d: Vector3) -> RigidBody3D:
	var gx := b.global_transform
	var rb := RigidBody3D.new()
	rb.collision_layer = CyborgDummy.LAYER_DEBRIS
	rb.collision_mask = 1
	rb.mass = 3.0
	get_parent().add_child(rb)
	rb.global_position = gx.origin
	b.get_parent().remove_child(b)
	rb.add_child(b)
	b.transform = Transform3D(gx.basis, Vector3.ZERO)
	var cs := CollisionShape3D.new()
	cs.shape = _shape(b)
	cs.transform = b.transform
	rb.add_child(cs)
	var j := Vector3(_rng.randf_range(-0.5, 0.5), 0.8, _rng.randf_range(-0.5, 0.5))
	rb.linear_velocity = (d * 0.8 + j) * 4.5
	rb.angular_velocity = Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * 6.0
	return rb


func _shape(b: CSGShape3D) -> Shape3D:
	if b is CSGBox3D:
		var s := BoxShape3D.new()
		s.size = (b as CSGBox3D).size
		return s
	var cy := CylinderShape3D.new()
	cy.radius = (b as CSGCylinder3D).radius
	cy.height = (b as CSGCylinder3D).height
	return cy


func _process(dt: float) -> void:
	if not alive: return
	for n in _regrow.keys():
		_regrow[n] -= dt
		if _regrow[n] <= 0.0: _pull(n)
	_fight(dt)


func _pull(n: String) -> void:
	_regrow.erase(n)
	var limb: Dictionary = limbs[n]
	var loose: Array = _loose.get(n, [])
	_loose.erase(n)
	Sfx.play_at(self, "power_vortex", global_position + Vector3.UP * 2.0)
	for i in loose.size():
		var rb: RigidBody3D = loose[i]
		if not is_instance_valid(rb): continue
		rb.freeze = true
		var to: Transform3D = limb["node"].global_transform * _home[n][i]
		var tw := create_tween()
		tw.tween_interval(00.03 * i)
		tw.tween_property(rb, "global_transform", to, pull_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_callback(_snap.bind(n, i))


func _snap(n: String, i: int) -> void:
	var limb: Dictionary = limbs[n]
	var b: CSGShape3D = limb["bits"][i]
	var rb := b.get_parent()
	rb.remove_child(b)
	limb["node"].add_child(b)
	b.transform = _home[n][i]
	rb.queue_free()
	if i < limb["bits"].size() - 1: return
	limb["on"] = true
	Sfx.play_at(self, "clang", limb["node"].global_position)


func _enrage() -> void:
	_rage = 1.6
	enraged.emit()
	var j := _juice()
	if j != null:
		j.shake(0.8, 0.6)
		j.hitstop(120.0)
	Sfx.play_at(self, "clang", global_position + Vector3.UP * 3.0)
	for n in limbs.keys():
		for b in limbs[n]["bits"]:
			var mat = b.get("material")
			if mat is StandardMaterial3D:
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.15, 0.1)
				mat.emission_energy_multiplier = 1.4


func _fight(dt: float) -> void:
	if player == null: return
	var to := player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	if dist > 0.1: rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-3.0 * dt))
	_cool -= dt
	if _swing > 0.0:
		_swinging(dt, to, dist)
		return
	for n in ["ArmL", "ArmR"]:
		var arm: Node3D = limbs[n]["node"]
		arm.rotation.x = lerpf(arm.rotation.x, 0.0, 1.0 - exp(-6.0 * dt))
	var legs: bool = limbs["LegL"]["on"] and limbs["LegR"]["on"]
	if dist > swing_range * 0.8:
		var k := 1.0 if legs else 0.45
		global_position += to.normalized() * speed * k * _rage * dt
		_bob += dt * 6.0 * k
		$Body.position.y = 2.4 + absf(sin(_bob)) * 0.12
	elif _cool <= 0.0 and (limbs["ArmL"]["on"] or limbs["ArmR"]["on"]):
		_swing = 0.8
		_hit_done = false
		_cool = 2.5 / _rage
		Sfx.play_at(self, "swing", global_position + Vector3.UP * 3.0)
		_tell_swing()


func _swinging(dt: float, to: Vector3, dist: float) -> void:
	_swing -= dt
	var t := 1.0 - _swing / 0.8
	for n in ["ArmL", "ArmR"]:
		var arm: Node3D = limbs[n]["node"]
		if limbs[n]["on"]: arm.rotation.x = 1.6 * sin(t * PI)
	if _hit_done or _swing > 0.4 or dist > swing_range or health == null: return
	_hit_done = true
	health.take_hit(damage, to.normalized())


func _die() -> void:
	alive = false
	Wallet.add(25)   # boss scrap
	for n in LIMBS:
		if not limbs[n]["on"]: continue
		limbs[n]["on"] = false
		for b in limbs[n]["bits"]: _drop(b, Vector3.UP)
	_drop($Body, Vector3.UP)
	Sfx.play_at(self, "die", global_position + Vector3.UP * 2.0)
	var j := _juice()
	if j != null:
		j.shake(0.7, 0.6)
		j.slowmo(0.3, 0.7)
	destroyed.emit()
	var tw := create_tween()
	tw.tween_interval(4.0)
	tw.tween_callback(queue_free)


func _scatter_bits(n: String) -> void:
	var limb := get_node(n) as Node3D
	var big := []
	for c in limb.get_children():
		if c is CSGBox3D or c is CSGCylinder3D: big.append(c)
	var kinds := $Scrap.get_children()
	for i in bits_per_limb:
		var host: CSGShape3D = big[_rng.randi() % big.size()]
		var s := Vector3.ONE * 0.5
		if host is CSGBox3D: s = host.size
		elif host is CSGCylinder3D: s = Vector3(host.radius * 2.0, host.height, host.radius * 2.0)
		var p := (kinds[_rng.randi() % kinds.size()] as CSGShape3D).duplicate() as CSGShape3D
		p.name = "Bit%d" % i
		p.position = host.position + host.basis * Vector3(_rng.randf_range(-s.x, s.x), _rng.randf_range(-s.y, s.y), _rng.randf_range(-s.z, s.z)) * 0.55
		p.rotation = Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU
		limb.add_child(p)


func _assemble() -> void:
	var i := 0
	for n in LIMBS:
		for b in limbs[n]["bits"]:
			var home: Transform3D = b.transform
			var away := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.2, 1.0), _rng.randf_range(-1.0, 1.0)).normalized() * 6.0
			b.position = home.origin + away
			var tw := create_tween()
			tw.tween_interval(0.02 * i)
			tw.tween_property(b, "transform", home, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			i += 1


func _juice() -> Juice:
	return get_tree().current_scene.get_node_or_null("Slash/Juice") as Juice


func _tell_swing() -> void:
	var m = $Body.get("material")
	if m is StandardMaterial3D:
		m.emission_enabled = true
		m.emission = Color(1.0, 0.9, 0.3)
		var tw := create_tween()
		tw.tween_property(m, "emission_energy_multiplier", 0.0, 0.4).from(2.5)
