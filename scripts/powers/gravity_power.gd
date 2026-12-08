extends Power
class_name GravityPower
# crushes every robot near you flat for a bit

@export var reach := 7.0
@export var crush_range := 2.6
@export var hold := 2.5

var _held: Array[Node] = []
var _crushing: Array[Node] = []


func _ready() -> void:
	label = "GRAVITY"
	description = "slam every robot near you into the floor and hold them there"
	max_note = "they stay down a second longer"
	cooldown_time = 10.0
	key = 9


func on_maxed() -> void:
	hold += 1.0


func has_target(ctx: Dictionary) -> bool:
	return enemy_within(ctx, reach)


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Node3D
	var spawner := ctx.get("spawner") as DummySpawner
	if player == null or spawner == null: return
	var at := player.global_position
	Power.burst_ring(self, at, reach, Color(0.25, 0.05, 0.4), 0.4)
	Sfx.play_at(self, "power_slam", at)
	var crushed := 0
	for e in spawner.all():
		if not e.alive: continue
		var flat := e.global_position - at
		flat.y = 0.0
		var d := flat.length()
		if d > reach: continue
		e.process_mode = Node.PROCESS_MODE_DISABLED
		_lines(e.global_position)
		if d <= crush_range:
			_crush(e)
			crushed += 1
		else:
			_pin(e)
			_held.append(e)
	var juice := ctx.get("juice") as Juice
	if juice != null:
		juice.shake(0.6, 0.45)
		if crushed > 0: juice.hitstop(55.0)
	get_tree().create_timer(hold, true, false, true).timeout.connect(_release)


func _release() -> void:
	for e in _held:
		if not is_instance_valid(e): continue
		e.process_mode = Node.PROCESS_MODE_INHERIT
		var tw := create_tween().set_parallel(true)
		tw.tween_property(e.model, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(e.model, "position:y", 0.0, 0.3)
	_held.clear()


func _puff(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 0.5
	p.mesh = bm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.material_override = m
	p.one_shot = true
	p.local_coords = true
	p.amount = Power.fx_amount(18)
	p.lifetime = 0.5
	p.explosiveness = 1.0
	p.direction = Vector3(1, 0.3, 0)
	p.spread = 180.0
	p.flatness = 0.6
	p.gravity = Vector3(0, -3, 0)
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.22
	p.color = Color(0.5, 0.4, 0.32)
	Power.scene_of(self).add_child(p)
	p.global_position = at + Vector3.UP * 0.15
	p.emitting = true
	get_tree().create_timer(1.0, true, false, true).timeout.connect(p.queue_free)

# knees buckle, forced to the dirt
func _pin(e) -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(e.model, "scale", Vector3(1.15, 0.6, 1.15), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(e.model, "position:y", -0.12, 0.12)
	if e.torso != null:
		tw.tween_property(e.torso, "rotation:x", 0.7, 0.14)
	_puff(e.global_position)

# too close, the force flattens it and it breaks apart
func _crush(e) -> void:
	create_tween().tween_property(e.model, "scale", Vector3(1.75, 0.12, 1.75), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_puff(e.global_position)
	_puff(e.global_position)
	_crushing.append(e)
	get_tree().create_timer(0.16, true, false, true).timeout.connect(_shatter)

func _shatter() -> void:
	for e in _crushing:
		if is_instance_valid(e) and e.alive:
			e.process_mode = Node.PROCESS_MODE_INHERIT
			var parts: Array[String] = ["torso", "head", "arm_l", "arm_r"]
			e.apply_cut(parts, Vector3.DOWN, 2.2)
	_crushing.clear()

# bright bars pressing straight down on the body
func _lines(at: Vector3) -> void:
	var root := Node3D.new()
	root.name = "GravLines"
	Power.scene_of(self).add_child(root)
	root.global_position = at
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.75, 0.45, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.6, 0.2, 1.0)
	mat.emission_energy_multiplier = 4.0
	for i in 9:
		var a := TAU * i / 9.0
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.035, 1.7, 0.035)
		bar.mesh = bm
		bar.material_override = mat
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.position = Vector3(sin(a) * 0.5, 2.4, cos(a) * 0.5)
		root.add_child(bar)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(bar, "position:y", 0.85, 0.2).set_delay(i * 0.015)
		tw.tween_property(bar, "scale:y", 0.25, 0.2).set_delay(i * 0.015)
	get_tree().create_timer(hold, true, false, true).timeout.connect(_fade_lines.bind(root))

func _fade_lines(root: Node3D) -> void:
	if not is_instance_valid(root):
		return
	var ft := create_tween()
	ft.tween_property(root, "scale", Vector3.ONE * 0.01, 0.25)
	ft.tween_callback(root.queue_free)
