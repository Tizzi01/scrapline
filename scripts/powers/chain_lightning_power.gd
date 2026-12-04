class_name ChainLightningPower
extends Power
# arc of electricity that chains through up to 4 enemies

@export var chain_range: float = 7.0
@export var max_chains: int = 4


func _ready() -> void:
	label = "BOLT"
	description = "lightning jumps through up to 4 robots, knocking arms off"
	max_note = "jumps through 2 more robots"
	cooldown_time = 10.0
	key = 6


func on_maxed() -> void:
	max_chains += 2   # MAX: jumps through 2 more robots


func has_target(ctx: Dictionary) -> bool:
	return enemy_within(ctx, chain_range)


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Player
	var spawner := ctx.get("spawner") as DummySpawner
	var juice := ctx.get("juice") as Juice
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

	# the whole chain lands in one crack, longer when it jumped further
	if juice != null and chained > 0:
		juice.hitstop(30.0 + 12.0 * chained)
		juice.shake(0.15, 0.2)


# jagged bolt: the straight line cut into SEGMENTS pieces, inner points kicked sideways at random
const SEGMENTS := 6
const JAG := 0.35


func _arc(from_pos: Vector3, to_pos: Vector3) -> void:
	# chest height, so the bolt does not run along the ground
	var a := from_pos + Vector3.UP * 0.9
	var b := to_pos + Vector3.UP * 0.9
	if a.distance_to(b) < 0.1:
		return

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.9, 1.0, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.3, 0.7, 1.0)
	mat.emission_energy_multiplier = 5.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# all segments under one node so they fade and free together
	var bolt := Node3D.new()
	Power.scene_of(self).add_child(bolt)
	var prev := a
	for i in range(1, SEGMENTS + 1):
		var p := a.lerp(b, float(i) / float(SEGMENTS))
		if i < SEGMENTS:   # both ends stay put, only the middle points jag
			p += Vector3(randf_range(-JAG, JAG), randf_range(-JAG, JAG), randf_range(-JAG, JAG))
		_segment(bolt, prev, p, mat)
		prev = p

	# flicker twice like a real arc, then fade
	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.25, 0.04)
	tw.tween_property(mat, "albedo_color:a", 1.0, 0.04)
	tw.tween_property(mat, "albedo_color:a", 0.3, 0.05)
	tw.tween_property(mat, "albedo_color:a", 1.0, 0.05)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tw.tween_callback(bolt.queue_free)


# one thin cylinder from `from` to `to`
func _segment(bolt: Node3D, from: Vector3, to: Vector3, mat: Material) -> void:
	var diff := to - from
	var cyl := CylinderMesh.new()
	cyl.height = diff.length()
	cyl.top_radius = 0.03
	cyl.bottom_radius = 0.03
	cyl.radial_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# a cylinder stands along +Y, so build a basis whose Y points from -> to
	var y_axis := diff.normalized()
	var ref := Vector3.RIGHT if absf(y_axis.dot(Vector3.UP)) > 0.9 else Vector3.UP
	var x_axis := ref.cross(y_axis).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	mi.transform = Transform3D(Basis(x_axis, y_axis, z_axis), (from + to) * 0.5)
	bolt.add_child(mi)


func _sparks(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.emitting = true
	p.one_shot = true
	p.amount = Power.fx_amount(20)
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
