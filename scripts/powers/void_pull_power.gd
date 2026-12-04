class_name VoidPullPower
extends Power
# sucks every living enemy across the whole map straight to the player then detonates

@export var pull_duration: float = 0.8
@export var kill_radius: float = 1.5


func _ready() -> void:
	label = "VOID"
	description = "drag every robot on the map to you, the close ones shatter"
	max_note = "more of the pulled robots shatter"
	cooldown_time = 14.0
	key = 9


func on_maxed() -> void:
	kill_radius *= 1.6   # MAX: more of the pulled robots shatter


func has_target(ctx: Dictionary) -> bool:
	return enemy_within(ctx, 1000.0)   # pulls from anywhere on the map, just needs one robot alive


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Player
	var spawner := ctx.get("spawner") as DummySpawner
	var juice := ctx.get("juice") as Juice
	if player == null or spawner == null:
		return

	var enemies := spawner.all()
	if enemies.is_empty():
		return

	_vortex(player.global_position)

	var elapsed := 0.0
	var speed_base := 12.0

	while elapsed < pull_duration:
		await get_tree().physics_frame
		# one fixed physics step per loop, unscaled: the pull is always the same number of frames,
		# whatever the screen rate is and whatever slow motion is running at the time
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		elapsed += dt
		var t := elapsed / pull_duration
		# robots (or hinge, on a scene change) can be freed during the pull
		if not is_instance_valid(player):
			return
		var center := player.global_position

		for e in enemies:
			if not is_instance_valid(e) or not e.alive:
				continue
			var diff := center - e.global_position
			diff.y = 0.0
			var dist := diff.length()
			if dist < 0.3:
				continue
			var speed := speed_base * (1.0 + 2.0 * t) / maxf(dist * 0.4, 0.5)
			e.global_position += diff.normalized() * speed * dt
			e.global_position.y = 0.0

	# detonate
	if juice != null:
		juice.shake(0.4, 0.5)

	var center := player.global_position
	Power.burst_ring(self, center, kill_radius, Color(0.35, 0.1, 0.6), 0.22)
	var shattered := 0
	for e in enemies:
		if not is_instance_valid(e) or not e.alive:
			continue
		var dist := e.global_position.distance_to(center)
		var dir := (e.global_position - center).normalized()
		dir.y = 0.4
		if dist <= kill_radius:
			e.apply_cut(["torso", "head", "arm_l", "arm_r"], dir, 2.0)
			shattered += 1
		else:
			e.apply_cut(["arm_l"], dir, 1.2)

	if juice != null and shattered > 0:
		juice.hitstop(70.0)   # short freeze-frame so the shatter lands


func _vortex(center: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.emitting = true
	p.one_shot = false
	p.amount = Power.fx_amount(60)
	p.lifetime = pull_duration + 0.3
	p.spread = 180.0
	p.direction = Vector3.UP
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.angular_velocity_min = -180.0
	p.angular_velocity_max = 180.0
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.2
	p.color = Color(0.3, 0.0, 0.5, 1.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 5.0
	Power.scene_of(self).add_child(p)
	p.global_position = center + Vector3.UP * 0.5
	get_tree().create_timer(pull_duration + 0.5, true, false, true).timeout.connect(p.queue_free)
