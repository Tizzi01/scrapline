class_name NukePower
extends Power
# white flash, shockwave ring, kills every robot on screen

@export var flash_duration: float = 0.4


func _ready() -> void:
	label = "NUKE"
	description = "white flash, every robot on screen dies"
	cooldown_time = 15.0
	key = 4


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Player
	var spawner := ctx.get("spawner") as DummySpawner
	var juice := ctx.get("juice") as Juice
	if player == null or spawner == null:
		return

	_flash()
	_shockwave(player)

	if juice != null:
		juice.shake(0.45, 0.6)
		juice.slowmo(0.3, 0.3)   # the wipe plays out slow so every robot coming apart reads

	# wait a frame so the flash is visible before the goo pops
	await get_tree().physics_frame
	if not is_instance_valid(player) or not is_instance_valid(spawner):
		return   # scene changed during that frame

	var killed := 0
	for e in spawner.all():
		if e.alive:
			var dir := (e.global_position - player.global_position).normalized()
			dir.y = 0.5
			e.apply_cut(["torso", "head"], dir, 2.5)
			killed += 1

	# short freeze-frame so the wipe lands (Juice owns time_scale, this asks it nicely)
	if juice != null and killed > 0:
		juice.hitstop(80.0)


func _flash() -> void:
	var layer := Power.fx_layer(self)   # full-screen flash: the HUD's effects layer, under the buttons
	if layer == null:
		return

	var rect := ColorRect.new()
	rect.name = "NukeFlash"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.color = Color(1.0, 0.98, 0.9, 1.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)

	var tw := create_tween()
	tw.tween_property(rect, "modulate:a", 0.0, flash_duration).set_trans(Tween.TRANS_EXPO)
	tw.tween_callback(rect.queue_free)


# expanding shockwave ring on the ground
func _shockwave(player: Player) -> void:
	var p := CPUParticles3D.new()
	p.name = "NukeShockwave"
	p.emitting = true
	p.one_shot = true
	p.amount = Power.fx_amount(60)
	p.lifetime = 0.7
	p.explosiveness = 1.0
	# a zero direction gives the particles no velocity, so spray every way and flatten onto the ground
	p.direction = Vector3(1, 0, 0)
	p.spread = 180.0
	p.flatness = 1.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 14.0
	p.scale_amount_min = 0.1
	p.scale_amount_max = 0.2
	p.color = Color(1.0, 0.85, 0.3, 1.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_radius = 0.2
	p.emission_ring_height = 0.05
	p.emission_ring_axis = Vector3.UP
	Power.scene_of(self).add_child(p)
	p.global_position = player.global_position + Vector3.UP * 0.1
	get_tree().create_timer(1.2, true, false, true).timeout.connect(p.queue_free)
