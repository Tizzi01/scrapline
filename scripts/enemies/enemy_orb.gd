class_name EnemyOrb
extends Node3D
# slow shot a ranged bot lobs, dodge it

var dir := Vector3.FORWARD
var speed := 9.0
var life := 2.5
var target: Node3D


func _ready() -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.4
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.9, 0.3, 1.0)
	m.emission_enabled = true
	m.emission = Color(0.7, 0.2, 0.9)
	mi.material_override = m
	add_child(mi)
	var tw := create_tween().set_loops()
	tw.tween_property(mi, "scale", Vector3.ONE * 1.3, 0.3)
	tw.tween_property(mi, "scale", Vector3.ONE * 0.85, 0.3)


func _physics_process(dt: float) -> void:
	global_position += dir * speed * dt
	life -= dt
	if life <= 0.0:
		queue_free()
		return
	if not is_instance_valid(target):
		return
	var c := target.global_position + Vector3.UP * 0.8
	if c.distance_to(global_position) < 0.7:
		var h := target.get_node_or_null("HingeHealth") as HingeHealth
		if h != null:
			h.take_hit(1, dir)
		queue_free()
