class_name HingeHealth
extends Node
# hinge's hearts, getting hit, knockback and respawn
# lives as a child of the Player, the AttackDirector adds it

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


func _ready() -> void:
	player = get_parent() as Player
	base_scale = player.pivot.scale
	hp = settings.max_hp
	changed.emit.call_deferred(hp, settings.max_hp)


func _physics_process(delta: float) -> void:
	invuln = maxf(0.0, invuln - delta)

	# knockback slide, walls still block it
	if knock_t > 0.0:
		knock_t -= delta
		player.move_and_collide(knock * delta)
		if knock_t <= 0.0 and alive:
			player.stunned = false


func take_hit(dmg: int, dir: Vector3) -> void:
	if not alive or invuln > 0.0:
		return

	hp = maxi(0, hp - dmg)
	invuln = settings.invuln_time
	changed.emit(hp, settings.max_hp)

	# shove him away from the robot, short stun
	player.stunned = true
	knock = dir * settings.knockback / 0.15
	knock_t = 0.15

	_squash()
	_hurt_fx(dir)

	if hp == 0:
		_die()
	else:
		Sfx.play(self, "hurt")


# quick squash so the hit reads
func _squash() -> void:
	var tw := create_tween()
	tw.tween_property(player.pivot, "scale", base_scale * Vector3(1.25, 0.8, 1.25), 0.05)
	tw.tween_property(player.pivot, "scale", base_scale, 0.18).set_trans(Tween.TRANS_BACK)


# flatten, wait, pop back up with full hearts
func _die() -> void:
	alive = false
	player.stunned = true
	Sfx.play(self, "die", 0.0)
	died.emit()

	var tw := create_tween()
	tw.tween_property(player.pivot, "scale", base_scale * Vector3(1.0, 0.1, 1.0), 0.3)
	tw.tween_interval(settings.respawn_delay)
	tw.tween_callback(_respawn)


func _respawn() -> void:
	hp = settings.max_hp
	alive = true
	player.stunned = false
	player.pivot.scale = base_scale
	changed.emit(hp, settings.max_hp)


# red flash on hinge + tiny freeze + camera shake so u feel it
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

	# clear it after a blink
	await get_tree().create_timer(0.12).timeout
	for m in meshes:
		if is_instance_valid(m):
			(m as MeshInstance3D).material_overlay = null
