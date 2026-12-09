class_name Bullet
extends Node3D
# the gun shot, flies straight and scraps the first robot it touches

var dir := Vector3.FORWARD
var speed := 42.0
var life := 1.2
var targets: Array = []


func _ready() -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.05, 0.7)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.9, 0.4)
	mi.material_override = m
	add_child(mi)
	look_at(global_position + dir, Vector3.UP)


func _physics_process(dt: float) -> void:
	global_position += dir * speed * dt
	life -= dt
	if life <= 0.0:
		queue_free()
		return
	for t in targets:
		if not is_instance_valid(t) or not t.alive:
			continue
		var c: Vector3 = t.global_position + Vector3.UP * 0.8
		if c.distance_to(global_position) < 0.6:
			var parts: Array[String] = ["torso", "head", "arm_l", "arm_r"]
			t.apply_cut(parts, dir, 1.6)
			var p := Power.puff()
			p.amount = 12
			p.lifetime = 0.25
			p.one_shot = true
			p.explosiveness = 1.0
			p.spread = 180.0
			p.initial_velocity_min = 3.0
			p.initial_velocity_max = 6.0
			p.scale_amount_min = 0.04
			p.scale_amount_max = 0.08
			p.color = Color(1.0, 0.85, 0.3)
			p.finished.connect(p.queue_free)
			get_parent().add_child(p)
			p.global_position = c
			p.emitting = true
			queue_free()
			return
