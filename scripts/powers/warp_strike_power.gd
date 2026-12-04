class_name WarpStrikePower
extends Power
# teleport behind the furthest enemy and slash through all in a line back to start

@export var reach: float = 25.0


func _ready() -> void:
	label = "WARP"
	description = "teleport behind the furthest robot and cut everything on the way back"
	max_note = "can warp to robots 10 m further away"
	cooldown_time = 12.0
	key = 8


func on_maxed() -> void:
	reach += 10.0   # MAX: can warp to robots 10 m further away


func has_target(ctx: Dictionary) -> bool:
	return enemy_within(ctx, reach)


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Player
	var spawner := ctx.get("spawner") as DummySpawner
	var juice := ctx.get("juice") as Juice
	if player == null or spawner == null:
		return

	var enemies := spawner.all()
	if enemies.is_empty():
		return

	# pick the furthest living enemy within reach
	var target: Node3D = null
	var best_dist := 0.0
	for e in enemies:
		if not e.alive:
			continue
		var d := player.global_position.distance_to(e.global_position)
		if d <= reach and d > best_dist:
			best_dist = d
			target = e

	if target == null:
		return

	var origin := player.global_position
	# land 1.2m behind the target (away from player)
	var to_target := (target.global_position - origin).normalized()
	var land := target.global_position + to_target * 1.2
	land.y = player.global_position.y

	# ghost trail at start position
	_ghost(player)

	# teleport
	player.teleport(land)

	if juice != null:
		juice.shake(0.25, 0.25)
		juice.slowmo(0.35, 0.3)   # a beat of slow motion so the jump across the yard reads

	await get_tree().physics_frame

	# slash through every enemy between land and original origin
	var slash_dir := (origin - land).normalized()
	var cut := 0
	for e in enemies:
		if not is_instance_valid(e) or not e.alive:   # a frame passed, it may be gone
			continue
		# check if enemy is roughly on the line from land back to origin
		var to_e := e.global_position - land
		var proj := to_e.dot(slash_dir)
		if proj < 0.0 or proj > best_dist + 2.0:
			continue
		var perp := (to_e - slash_dir * proj).length()
		if perp > 2.5:
			continue
		e.apply_cut(["torso", "head"], slash_dir, 1.6)
		cut += 1

	_slash_line(land, origin)

	# the line of cuts lands as one heavy frame
	if juice != null and cut > 0:
		juice.hitstop(50.0 + 15.0 * cut)


func _ghost(player: Player) -> void:
	var pivot := player.get_node_or_null("ModelPivot") as Node3D
	if pivot == null:
		return
	# copy without scripts: the model's own scripts rebuild or remove children on start,
	# which breaks the copy ("Child node disappeared while duplicating"), and a ghost needs none
	var ghost := pivot.duplicate(Node.DUPLICATE_GROUPS) as Node3D
	if ghost == null:
		return
	Power.scene_of(self).add_child(ghost)
	ghost.global_transform = pivot.global_transform

	# one shared see-through purple material for the whole ghost, faded once
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.6, 0.0, 0.9, 0.5)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for mi in ghost.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat

	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.4)
	tw.tween_callback(ghost.queue_free)


func _slash_line(from_pos: Vector3, to_pos: Vector3) -> void:
	var diff := to_pos - from_pos
	var length := diff.length()
	if length < 0.1:
		return
	# waist height: at foot height half of the line sat inside the floor
	var mid := (from_pos + to_pos) * 0.5 + Vector3.UP * 0.8

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.08, length, 0.08)
	mesh_inst.mesh = box

	var y_axis := diff.normalized()
	var ref := Vector3.RIGHT if abs(y_axis.dot(Vector3.UP)) > 0.9 else Vector3.UP
	var x_axis := ref.cross(y_axis).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	mesh_inst.transform = Transform3D(Basis(x_axis, y_axis, z_axis), mid)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.8, 0.2, 1.0, 0.9)
	mat.emission_enabled = true
	mat.emission = Color(0.6, 0.0, 0.9)
	mat.emission_energy_multiplier = 4.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_inst.material_override = mat

	Power.scene_of(self).add_child(mesh_inst)

	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tw.tween_callback(mesh_inst.queue_free)
