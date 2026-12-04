class_name ShieldPower
extends Power
# bubble around hinge: no damage for a few seconds, and a small push that disarms robots right next to him

@export var duration: float = 4.0
@export var push_radius: float = 2.5

var _bubble: MeshInstance3D = null


func _ready() -> void:
	label = "SHIELD"
	description = "4 seconds of no damage, robots right next to you lose their arms"
	max_note = "the bubble lasts 2 seconds longer"
	cooldown_time = 12.0
	key = 10   # the 0 key


func on_maxed() -> void:
	duration += 2.0   # MAX: bubble lasts 2 seconds longer


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Player
	var spawner := ctx.get("spawner") as DummySpawner
	if player == null:
		return

	# HingeHealth already ignores hits while invuln > 0, same as the dodge uses
	var health := player.get_node_or_null("HingeHealth") as HingeHealth
	if health != null:
		health.invuln = maxf(health.invuln, duration)

	if spawner != null:
		for e in spawner.all():
			var flat := e.global_position - player.global_position
			flat.y = 0.0
			if flat.length() <= push_radius:
				e.apply_cut(["arm_l", "arm_r"], flat.normalized() + Vector3.UP * 0.3, 1.0)

	_show_bubble(player)
	Power.burst_ring(self, player.global_position, push_radius, Color(0.4, 0.85, 1.0), 0.25)


func _show_bubble(player: Player) -> void:
	if _bubble != null and is_instance_valid(_bubble):
		_bubble.queue_free()

	_bubble = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.1
	sphere.height = 2.2
	_bubble.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.85, 1.0, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(0.3, 0.7, 1.0)
	mat.emission_energy_multiplier = 1.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bubble.material_override = mat
	_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# child of the player so it follows him around
	player.add_child(_bubble)
	_bubble.position = Vector3(0, 0.9, 0)

	# pop in, gentle pulse, then fade out at the end
	_bubble.scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.tween_property(_bubble, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in int(duration / 0.5) - 1:
		tw.tween_property(mat, "albedo_color:a", 0.15 if i % 2 == 0 else 0.25, 0.5)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	tw.tween_callback(_bubble.queue_free)
