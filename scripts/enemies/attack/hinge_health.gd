class_name HingeHealth
extends Node

const Upgrades := preload("res://scripts/core/upgrades.gd")

signal changed(hp: int, max_hp: int)
signal died

var settings: AttackSettings
var player: Player
var hp := 5
var alive := true
var invuln := 0.0

var knock := Vector3.ZERO
var knock_t := 0.0
var base_scale := Vector3.ONE
var _die_tween: Tween = null


func max_hp() -> int:
	return int(settings.get("max_hp")) + Upgrades.hp_bonus()


func _ready() -> void:
	player = get_parent() as Player
	base_scale = player.pivot.scale
	hp = max_hp()
	changed.emit.call_deferred(hp, max_hp())


func _physics_process(delta: float) -> void:
	invuln = maxf(0.0, invuln - delta)

	if knock_t > 0.0:
		knock_t -= delta
		player.move_and_collide(knock * delta)
		if knock_t <= 0.0 and alive:
			player.stunned = false


func take_hit(dmg: int, dir: Vector3) -> void:
	if not alive or invuln > 0.0:
		return

	hp = maxi(0, hp - dmg)
	invuln = settings.invuln_time * Upgrades.guard_mult()
	changed.emit(hp, max_hp())

	player.stunned = true
	knock = dir * settings.knockback / 0.15
	knock_t = 0.15

	_squash()
	_hurt_fx(dir)

	if hp == 0:
		_die()
	else:
		Sfx.play(self, "hurt")


func _squash() -> void:
	var tw := create_tween()
	tw.tween_property(player.pivot, "scale", base_scale * Vector3(1.25, 0.8, 1.25), 0.05)
	tw.tween_property(player.pivot, "scale", base_scale, 0.18).set_trans(Tween.TRANS_BACK)


func _die() -> void:
	alive = false
	player.stunned = true
	Sfx.play(self, "die", 0.0)
	died.emit()
	_flash_white()
	_erupt(Color(1.0, 0.45, 0.25))

	_die_tween = create_tween()
	_die_tween.tween_property(player.pivot, "scale", base_scale * 1.25, 0.05)
	_die_tween.tween_property(player.pivot, "scale", Vector3.ONE * 0.01, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_die_tween.tween_callback(func() -> void: player.pivot.visible = false)
	_die_tween.tween_interval(maxf(0.2, settings.respawn_delay * 0.5))
	_die_tween.tween_callback(_respawn_elsewhere)


# spare life
func revive() -> void:
	if alive:
		return
	if _die_tween != null and _die_tween.is_valid():
		_die_tween.kill()
	_respawn()
	invuln = maxf(invuln, settings.invuln_time)


func _respawn_elsewhere() -> void:
	player.teleport(random_spot())
	_respawn()


func _respawn() -> void:
	hp = max_hp()
	alive = true
	player.stunned = false
	player.pivot.scale = base_scale
	player.pivot.visible = true
	invuln = maxf(invuln, 0.8)   # the flicker is a grace period too
	changed.emit(hp, max_hp())
	_flicker_in()
	_erupt(Color(0.55, 0.85, 1.0))


func random_spot() -> Vector3:
	var scene := get_tree().current_scene if player.owner == null else player.owner
	var chapter: Node = scene.get_node_or_null("Junkyard") if scene != null else null
	var half := Vector2(9.0, 11.0)
	if chapter != null and chapter.get("arena_size") != null:
		half = (chapter.get("arena_size") as Vector2) * 0.5 - Vector2(1.5, 1.5)
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.8
	q.shape = ball
	q.collision_mask = 1
	q.exclude = [player.get_rid()]
	var here := player.global_position
	for i in 20:
		var p := Vector3(randf_range(-half.x, half.x), 0.0, randf_range(-half.y, half.y))
		if Vector2(p.x - here.x, p.z - here.z).length() < 4.0:
			continue
		q.transform = Transform3D(Basis(), p + Vector3(0, 0.9, 0))
		if space.intersect_shape(q, 1).is_empty():
			return p
	if chapter != null and chapter.get("spawn") != null:
		return chapter.get("spawn")
	return here


func _flicker_in() -> void:
	var tw := create_tween().set_ignore_time_scale(true)
	for i in 6:
		tw.tween_callback(func() -> void: player.pivot.visible = i % 2 == 1)
		tw.tween_interval(0.07)
	tw.tween_callback(func() -> void: player.pivot.visible = true)


func _erupt(col: Color) -> void:
	for i in 4:
		get_tree().create_timer(0.07 * i, true, false, true).timeout.connect(_ring_up.bind(col, i))


func _ring_up(col: Color, i: int) -> void:
	if not is_inside_tree() or player == null:
		return
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col, 0.95)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.0
	var mi := MeshInstance3D.new()
	mi.name = "BurstRing"
	mi.mesh = torus
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(mi)
	mi.global_position = player.global_position + Vector3.UP * 0.1
	mi.rotation.x = 0.25 if i % 2 == 0 else -0.25
	mi.scale = Vector3(0.3, 0.3, 0.3)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(2.6, 0.5, 2.6), 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "position:y", mi.position.y + 1.9, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.4).set_delay(0.1)
	tw.chain().tween_callback(mi.queue_free)


func _flash_white() -> void:
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color(1, 1, 1, 0.9)
	white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var meshes := player.pivot.find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		(m as MeshInstance3D).material_overlay = white
	await get_tree().create_timer(0.1).timeout
	for m in meshes:
		if is_instance_valid(m) and (m as MeshInstance3D).material_overlay == white:
			(m as MeshInstance3D).material_overlay = null


func _hurt_fx(dir: Vector3) -> void:
	var juice := get_tree().current_scene.get_node_or_null("Slash/Juice") as Juice
	if juice != null:
		juice.hitstop(60.0)
		juice.shake(0.22, 0.25, dir)

	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color(1.0, 0.15, 0.1, 0.55)
	red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var meshes := player.pivot.find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		(m as MeshInstance3D).material_overlay = red

	await get_tree().create_timer(0.12).timeout
	for m in meshes:
		if is_instance_valid(m):
			(m as MeshInstance3D).material_overlay = null
