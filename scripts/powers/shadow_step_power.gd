class_name ShadowStepPower
extends Power

@export var reach: float = 8.0
@export var afterimage_count: int = 4


func _ready() -> void:
	label = "STEP"
	description = "blink through every robot nearby, cutting each one, then snap back"
	max_note = "blinks between robots 3 m further apart"
	cooldown_time = 8.0
	key = 2


func on_maxed() -> void:
	reach += 3.0


func has_target(ctx: Dictionary) -> bool:
	return enemy_within(ctx, reach)


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Player
	var spawner := ctx.get("spawner") as DummySpawner
	if player == null or spawner == null:
		return

	var enemies := spawner.all()
	if enemies.is_empty():
		return

	_spawn_afterimages(player, afterimage_count)

	var origin := player.global_position
	enemies.sort_custom(func(a: CyborgDummy, b: CyborgDummy) -> bool:
		return a.global_position.distance_to(origin) < b.global_position.distance_to(origin))

	var prev := origin
	for e in enemies:
		# a frame passes per hop, things get freed
		if not is_instance_valid(player):
			return
		if not is_instance_valid(e) or not e.alive:
			continue
		if e.global_position.distance_to(prev) > reach:
			continue

		# whole model copy, one per hop is enough
		_spawn_afterimages(player, 1)

		var dir := (e.global_position - prev).normalized()
		var land := e.global_position - dir * 0.6
		land.y = 0.0
		player.teleport(land)
		prev = land
		Sfx.play_at(self, "power_step", land + Vector3.UP * 0.8, 0.1)

		if e.alive:
			e.apply_cut(["torso", "head"], dir, 1.5)
			var juice := ctx.get("juice") as Juice
			if juice != null:
				juice.hitstop(35.0)

		await get_tree().physics_frame

	await get_tree().create_timer(0.12, true, false, true).timeout
	if not is_instance_valid(player):
		return
	_spawn_afterimages(player, afterimage_count)
	player.teleport(origin)


func _spawn_afterimages(player: Player, count: int) -> void:
	var model: Node3D = player.get_node_or_null("ModelPivot") as Node3D
	if model == null:
		return
	if Quality.tier == Quality.LOW:
		count = mini(count, 2)
	for i in count:
		_one_afterimage(model, float(i))


func _one_afterimage(model: Node3D, idx: float) -> void:
	# no scripts in the copy, they rebuild children on start and break duplicate
	var ghost := model.duplicate(Node.DUPLICATE_GROUPS) as Node3D
	if ghost == null:
		return
	Power.scene_of(self).add_child(ghost)
	ghost.global_transform = model.global_transform

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.45, 1.0, 0.45 - idx * 0.07)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for mi in ghost.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat

	# Node3D has no modulate
	var tw := create_tween()
	tw.tween_interval(idx * 0.05)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	tw.tween_callback(ghost.queue_free)
