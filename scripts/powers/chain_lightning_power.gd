class_name ChainLightningPower
extends Power
# arc of electricity that chains through up to 4 enemies

@export var chain_range: float = 7.0
@export var max_chains: int = 4


func _ready() -> void:
	label = "BOLT"
	description = "lightning jumps through up to 4 robots, knocking arms off"
	cooldown_time = 10.0
	key = 6


func on_maxed() -> void:
	max_chains += 2   # MAX: jumps through 2 more robots


func has_target(ctx: Dictionary) -> bool:
	return enemy_within(ctx, chain_range)


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Player
	var spawner := ctx.get("spawner") as DummySpawner
	if player == null or spawner == null:
		return

	var enemies := spawner.all()
	var origin := player.global_position
	enemies.sort_custom(func(a: CyborgDummy, b: CyborgDummy) -> bool:
		return a.global_position.distance_to(origin) < b.global_position.distance_to(origin))

	var prev_pos := player.global_position
	var chained := 0

	for e in enemies:
		if chained >= max_chains:
			break
		if not e.alive:
			continue
		if e.global_position.distance_to(prev_pos) > chain_range:
			continue

		_arc(prev_pos, e.global_position)
		_sparks(e.global_position)

		var dir := (e.global_position - prev_pos).normalized()
		dir.y = 0.15
		e.apply_cut(["arm_l"], dir, 1.3)

		prev_pos = e.global_position
		chained += 1


func _arc(from_pos: Vector3, to_pos: Vector3) -> void:
	var diff := to_pos - from_pos
	var length := diff.length()
	if length < 0.1:
		return

	var mid := (from_pos + to_pos) * 0.5

	var mesh_inst := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.height = length
	cyl.top_radius = 0.03
	cyl.bottom_radius = 0.03
	cyl.radial_segments = 6
	mesh_inst.mesh = cyl

	var y_axis := diff.normalized()
	var ref := Vector3.RIGHT if abs(y_axis.dot(Vector3.UP)) > 0.9 else Vector3.UP
	var x_axis := ref.cross(y_axis).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	mesh_inst.transform = Transform3D(Basis(x_axis, y_axis, z_axis), mid)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.9, 1.0, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.3, 0.7, 1.0)
	mat.emission_energy_multiplier = 5.0
	mat.flags_unshaded = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_inst.material_override = mat

	Power.scene_of(self).add_child(mesh_inst)

	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tw.tween_callback(mesh_inst.queue_free)


func _sparks(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.emitting = true
	p.one_shot = true
	p.amount = 20
	p.lifetime = 0.4
	p.explosiveness = 0.9
	p.spread = 60.0
	p.direction = Vector3.UP
	p.gravity = Vector3(0, -4, 0)
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.12
	p.color = Color(0.4, 0.85, 1.0, 1.0)
	Power.scene_of(self).add_child(p)
	p.global_position = pos + Vector3.UP * 0.8
	get_tree().create_timer(0.8, true, false, true).timeout.connect(p.queue_free)
