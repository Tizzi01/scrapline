class_name ShadowStepPower
extends Power
# blink through every nearby enemy, cut them all, leave afterimage ghosts

@export var reach: float = 8.0        ## max distance to chain through
@export var afterimage_count: int = 4  ## ghost copies left behind per step


func _ready() -> void:
	label = "STEP"
	cooldown_time = 8.0
	key = 2


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Player
	var spawner := ctx.get("spawner") as DummySpawner
	if player == null or spawner == null:
		return

	var enemies := spawner.all()
	if enemies.is_empty():
		return

	# sort by distance
	var origin := player.global_position
	enemies.sort_custom(func(a: CyborgDummy, b: CyborgDummy) -> bool:
		return a.global_position.distance_to(origin) < b.global_position.distance_to(origin))

	# chain through enemies within reach
	var prev := origin
	for e in enemies:
		if not e.alive:
			continue
		if e.global_position.distance_to(prev) > reach:
			continue

		# leave afterimages at current pos before moving
		_spawn_afterimages(player)

		# teleport next to the enemy
		var dir := (e.global_position - prev).normalized()
		var land := e.global_position - dir * 0.6
		land.y = 0.0
		player.teleport(land)
		prev = land

		# cut it
		if e.alive:
			e.apply_cut(["torso", "head"], -dir, 1.5)

		await get_tree().physics_frame

	# snap back after a short pause
	await get_tree().create_timer(0.12, true, false, true).timeout
	_spawn_afterimages(player)
	player.teleport(origin)


# ghost copy of ModelPivot that fades out
func _spawn_afterimages(player: Player) -> void:
	var model: Node3D = player.get_node_or_null("ModelPivot") as Node3D
	if model == null:
		return
	for i in afterimage_count:
		_one_afterimage(model, float(i))


func _one_afterimage(model: Node3D, idx: float) -> void:
	var ghost := model.duplicate() as Node3D
	if ghost == null:
		return
	get_tree().current_scene.add_child(ghost)
	ghost.global_transform = model.global_transform

	var init_a := 0.45 - idx * 0.07
	var mats: Array[StandardMaterial3D] = []
	for mi in ghost.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.24, 0.45, 1.0, init_a)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.material_override = mat
		mats.append(mat)

	# tween material alpha (Node3D has no modulate)
	for mat in mats:
		var t := create_tween()
		t.tween_interval(idx * 0.05)
		t.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	get_tree().create_timer(idx * 0.05 + 0.35, true, false, true).timeout.connect(ghost.queue_free)
