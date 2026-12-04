class_name GroundSlamPower
extends Power
# shockwave ring + cuts all enemies within radius

@export var radius: float = 5.5
@export var shake_strength: float = 0.5
@export var shake_duration: float = 0.5


func _ready() -> void:
	label = "SLAM"
	description = "shockwave that kills every robot close to you"
	max_note = "the shockwave reaches 30% further"
	cooldown_time = 9.0
	key = 5


func on_maxed() -> void:
	radius *= 1.3   # MAX: shockwave reaches 30% further


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Player
	var spawner := ctx.get("spawner") as DummySpawner
	var juice := ctx.get("juice") as Juice
	if player == null or spawner == null:
		return

	var origin := player.global_position

	_ring(origin)
	Power.burst_ring(self, origin, radius, Color(1.0, 0.55, 0.15))

	if juice != null:
		juice.shake(shake_strength, shake_duration)

	await get_tree().physics_frame

	var hit := 0
	for e in spawner.all():
		if not e.alive:
			continue
		var diff := e.global_position - origin
		diff.y = 0.0
		if diff.length() > radius:
			continue
		var dir := diff.normalized() if diff.length() > 0.01 else Vector3(1, 0, 0)
		dir.y = 0.3
		e.apply_cut(["torso", "arm_l", "arm_r"], dir, 1.8)
		hit += 1

	if juice != null and hit > 0:
		juice.hitstop(60.0)   # short freeze-frame so the slam lands


func _ring(origin: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.emitting = true
	p.one_shot = true
	p.amount = Power.fx_amount(48)
	p.lifetime = 0.5
	p.explosiveness = 1.0
	# outward along the ground (a zero direction would leave every particle standing still)
	p.direction = Vector3(1, 0, 0)
	p.spread = 180.0
	p.flatness = 1.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 10.0
	p.scale_amount_min = 0.1
	p.scale_amount_max = 0.25
	p.color = Color(0.9, 0.6, 0.15, 1.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_radius = 0.3
	p.emission_ring_height = 0.05
	p.emission_ring_axis = Vector3.UP
	Power.scene_of(self).add_child(p)
	p.global_position = origin + Vector3.UP * 0.1
	get_tree().create_timer(1.0, true, false, true).timeout.connect(p.queue_free)
