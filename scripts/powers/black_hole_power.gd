class_name BlackHolePower
extends Power
# pull all robots toward hinge, then detonate: kills the ones that reach him

@export var pull_duration: float = 1.2   ## how long they get sucked in
@export var pull_force: float = 18.0     ## pull speed (scales with distance)
@export var kill_radius: float = 1.8     ## within this range = instant kill on detonation

var _pulling := false
var _targets: Array[CyborgDummy] = []


func _ready() -> void:
	label = "VORTEX"
	description = "pull every robot in, then blow up the ones that reach you"
	max_note = "robots blow up from further out"
	cooldown_time = 10.0
	key = 3


func on_maxed() -> void:
	kill_radius += 1.2   # MAX: robots blow up from further out


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Player
	var spawner := ctx.get("spawner") as DummySpawner
	if player == null or spawner == null or _pulling:
		return

	_targets = spawner.all()
	_pulling = true

	# vortex ring effect around hinge
	_spawn_ring(player)

	# pull loop using real time
	var elapsed := 0.0
	var prev_t := Time.get_ticks_msec()

	while _pulling and elapsed < pull_duration:
		await get_tree().physics_frame
		var now := Time.get_ticks_msec()
		var dt := float(now - prev_t) / 1000.0
		prev_t = now
		elapsed += dt
		if not is_instance_valid(player):   # scene changed during the pull
			_pulling = false
			return

		# move each live target toward hinge
		var center := player.global_position
		for e in _targets:
			if not is_instance_valid(e) or not e.alive:
				continue
			var diff := center - e.global_position
			diff.y = 0.0
			var dist := diff.length()
			if dist < 0.1:
				continue
			# stronger pull up close
			var speed := pull_force * (1.0 + 2.0 / maxf(dist, 0.5))
			e.global_position += diff.normalized() * speed * dt
			e.global_position.y = 0.0

	_pulling = false
	_detonate(player)


func _detonate(player: Player) -> void:
	var center := player.global_position
	var killed := false
	Power.burst_ring(self, center, kill_radius, Color(0.6, 0.2, 1.0), 0.22)
	for e in _targets:
		if not is_instance_valid(e) or not e.alive:
			continue
		var dist := e.global_position.distance_to(center)
		if dist <= kill_radius:
			var dir := (e.global_position - center).normalized()
			e.apply_cut(["torso", "head"], dir + Vector3.UP * 0.5, 2.0)
			killed = true
		else:
			# knockback
			var dir := (e.global_position - center).normalized()
			e.apply_cut(["arm_l", "arm_r"], dir, 1.0)

	if killed:
		# the blast: a shake and a freeze frame so the pop at the centre lands
		var juice := Power.scene_of(self).get_node_or_null("Slash/Juice") as Juice
		if juice != null:
			juice.shake(0.3, 0.4)
			juice.hitstop(70.0)

	_targets.clear()


func _spawn_ring(player: Player) -> void:
	# CPUParticles3D spiral pulled inward (compatible with mobile WebGL)
	var p := CPUParticles3D.new()
	p.name = "VortexRing"
	p.emitting = true
	p.one_shot = true
	p.amount = Power.fx_amount(40)
	p.lifetime = pull_duration + 0.3
	p.explosiveness = 0.0
	# spiral in: pulled toward the center while pushed sideways (a zero direction left them frozen in place)
	p.direction = Vector3(1, 0, 0)
	p.spread = 180.0
	p.flatness = 0.7
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.0
	p.radial_accel_min = -9.0
	p.radial_accel_max = -6.0
	p.tangential_accel_min = 6.0
	p.tangential_accel_max = 9.0
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.14
	p.color = Color(0.24, 0.45, 1.0, 0.9)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 3.5
	Power.scene_of(self).add_child(p)
	p.global_position = player.global_position + Vector3.UP * 0.8
	# clean up after it's done
	get_tree().create_timer(pull_duration + 0.6, true, false, true).timeout.connect(p.queue_free)
