class_name CooldownOrbs
extends Node
# glowing orbs spawn around the yard; walking into one cuts every power's cooldown in half

@export var spawn_every: float = 15.0
@export var max_orbs: int = 2
@export var orb_life: float = 14.0
@export var pickup_radius: float = 1.3
@export var cut_fraction: float = 0.5
@export var magnet_radius: float = 3.0   # inside this the orb drifts to hinge (easier on a phone)
@export var magnet_speed: float = 5.0    # m/s
@export var pickup_sound: AudioStream   # optional, plays on pickup (empty = silent)

const YARD_X := 7.0
const YARD_Z := 8.0

var _timer := 6.0
var _orbs: Array[Node3D] = []
var _born: Dictionary = {}   # orb -> spawn time in seconds


func _process(delta: float) -> void:
	var scene := Power.scene_of(self)
	if scene == null or scene.get("boot_done") != true:
		return
	var player := scene.get_node_or_null("Player") as Node3D
	if player == null:
		return

	_timer -= delta
	if _timer <= 0.0:
		_timer = spawn_every
		if _orbs.size() < max_orbs:
			_spawn(player.global_position)

	var now := Time.get_ticks_msec() / 1000.0
	for orb: Node3D in _orbs.duplicate():
		if not is_instance_valid(orb):
			_orbs.erase(orb)
			continue
		# bob and spin
		var age := now - float(_born[orb])
		orb.position.y = 0.7 + sin(age * 3.0) * 0.15
		orb.rotation.y += delta * 2.0

		var flat := orb.global_position - player.global_position
		flat.y = 0.0
		if flat.length() <= pickup_radius:
			_collect(orb)
		elif age >= orb_life:
			_expire(orb)
		elif flat.length() <= magnet_radius:
			# close enough: drift toward hinge so a near miss still picks it up
			orb.global_position -= flat.normalized() * minf(magnet_speed * delta, flat.length())


func _spawn(avoid: Vector3) -> void:
	# pick a spot that is not right on top of the player
	var pos := Vector3.ZERO
	for i in 8:
		pos = Vector3(randf_range(-YARD_X, YARD_X), 0.7, randf_range(-YARD_Z, YARD_Z))
		if Vector2(pos.x - avoid.x, pos.z - avoid.z).length() > 4.0:
			break

	var orb := Node3D.new()
	orb.name = "CooldownOrb"
	Power.scene_of(self).add_child(orb)
	orb.global_position = pos

	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.32
	sphere.height = 0.64
	sphere.radial_segments = 16
	sphere.rings = 8
	mesh.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.95, 1.0, 0.9)
	mat.emission_enabled = true
	mat.emission = Color(0.3, 0.85, 1.0)
	mat.emission_energy_multiplier = 3.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.add_child(mesh)

	# outer ring so it reads from the top-down camera
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.45
	torus.outer_radius = 0.55
	ring.mesh = torus
	var ring_mat := mat.duplicate() as StandardMaterial3D
	ring_mat.albedo_color = Color(1.0, 0.95, 0.5, 0.8)
	ring_mat.emission = Color(1.0, 0.85, 0.3)
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.add_child(ring)

	var sparkle := CPUParticles3D.new()
	sparkle.amount = Power.fx_amount(10)
	sparkle.lifetime = 0.9
	sparkle.direction = Vector3.UP
	sparkle.spread = 30.0
	sparkle.gravity = Vector3.ZERO
	sparkle.initial_velocity_min = 0.4
	sparkle.initial_velocity_max = 0.9
	sparkle.scale_amount_min = 0.04
	sparkle.scale_amount_max = 0.08
	sparkle.color = Color(0.6, 1.0, 1.0, 0.9)
	sparkle.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparkle.emission_sphere_radius = 0.35
	orb.add_child(sparkle)

	# pop in
	orb.scale = Vector3.ONE * 0.01
	create_tween().tween_property(orb, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_orbs.append(orb)
	_born[orb] = Time.get_ticks_msec() / 1000.0


func _collect(orb: Node3D) -> void:
	_orbs.erase(orb)
	_born.erase(orb)

	for c in get_parent().get_children():
		if c is Power:
			(c as Power).reduce_cooldown(cut_fraction)

	_burst(orb.global_position)
	_popup("COOLDOWNS HALVED")
	Power.play_once(self, pickup_sound)
	var juice := Power.scene_of(self).get_node_or_null("Slash/Juice") as Juice
	if juice != null:
		juice.shake(0.12, 0.2)
	orb.queue_free()


func _expire(orb: Node3D) -> void:
	_orbs.erase(orb)
	_born.erase(orb)
	var tw := create_tween()
	tw.tween_property(orb, "scale", Vector3.ONE * 0.01, 0.3)
	tw.tween_callback(orb.queue_free)


func _burst(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = Power.fx_amount(28)
	p.lifetime = 0.5
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.gravity = Vector3(0, -3, 0)
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 6.0
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.12
	p.color = Color(0.5, 1.0, 1.0, 1.0)
	Power.scene_of(self).add_child(p)
	p.global_position = pos
	get_tree().create_timer(0.9, true, false, true).timeout.connect(p.queue_free)


func _popup(text: String) -> void:
	var hud := Power.scene_of(self).get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return
	var lbl := Label.new()
	lbl.text = text
	lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	lbl.offset_left = -200.0
	lbl.offset_right = 200.0
	lbl.offset_top = 230.0   # below the WAVE banner (130 to 210)
	lbl.offset_bottom = 270.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 26)
	lbl.add_theme_color_override("font_color", Color(0.55, 1.0, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.1, 0.15))
	lbl.add_theme_constant_override("outline_size", 7)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(lbl)
	var tw := create_tween()
	tw.tween_property(lbl, "offset_top", 200.0, 0.9)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tw.tween_callback(lbl.queue_free)
