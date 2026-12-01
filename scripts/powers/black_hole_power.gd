class_name BlackHolePower
extends Power
# pull all robots toward hinge, then detonate — kills the ones that reach

@export var pull_duration: float = 1.2   ## how long they get sucked in
@export var pull_force: float = 18.0     ## pull speed (m/s, scales with distance)
@export var kill_radius: float = 1.8     ## within this range = instant kill on detonation

var _pulling := false
var _targets: Array[CyborgDummy] = []


func _ready() -> void:
	label = "VORTEX"
	cooldown_time = 10.0
	key = 3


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
		# tiny screen shake via juice
		var juice := get_tree().current_scene.get_node_or_null("Slash/Juice") as Juice
		if juice != null:
			juice.shake(0.22, 0.4)

	_targets.clear()


func _spawn_ring(player: Player) -> void:
	# CPUParticles3D spiral pulled inward (compatible with mobile WebGL)
	var p := CPUParticles3D.new()
	p.name = "VortexRing"
	p.emitting = true
	p.one_shot = true
	p.amount = 40
	p.lifetime = pull_duration + 0.3
	p.explosiveness = 0.0
	p.spread = 180.0
	p.direction = Vector3.ZERO
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.0
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.14
	p.color = Color(0.24, 0.45, 1.0, 0.9)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 3.5
	get_tree().current_scene.add_child(p)
	p.global_position = player.global_position + Vector3.UP * 0.8
	# clean up after it's done
	get_tree().create_timer(pull_duration + 0.6, true, false, true).timeout.connect(p.queue_free)
