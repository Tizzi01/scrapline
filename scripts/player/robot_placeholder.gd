@tool
extends Node3D
## PLACEHOLDER robot. Replace it by pointing Player.model_scene at the real model.
## Capsule body, boxy head, teal visor (the accent colour), a teal arrow on top of the head so the.
## Facing reads from straight above, shoulder pads, arms and a backpack. Front = -Z.

@export var palette: JunkTheme


func _ready() -> void:
	for c in get_children():
		if c.has_meta("generated"):
			c.queue_free()
	var th := palette if palette != null else JunkTheme.get_default()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var kit := MeshKit.new(rng, th)
	kit.face_jitter = 0.02
	kit.ao_h = 0.6
	kit.ao_min = 0.75
	var body := th.robot_body
	var dark := th.robot_dark
	# Legs and feet.
	for sx in [-1.0, 1.0]:
		kit.cyl(0.1, 0.12, 0.36, 7, MeshKit.xf(Vector3(sx * 0.15, 0.2, 0)), dark)
		kit.box(Vector3(0.18, 0.08, 0.28), MeshKit.xf(Vector3(sx * 0.15, 0.04, -0.04)), dark)
	# Capsule body.
	var cap := CapsuleMesh.new()
	cap.radius = 0.32
	cap.height = 0.95
	cap.radial_segments = 10
	cap.rings = 3
	kit.prim(cap, MeshKit.xf(Vector3(0, 0.82, 0)), body)
	# Chest plate and belt.
	kit.box(Vector3(0.34, 0.26, 0.06), MeshKit.xf(Vector3(0, 0.92, -0.3)), body.darkened(0.12))
	kit.cyl(0.335, 0.335, 0.08, 10, MeshKit.xf(Vector3(0, 0.6, 0)), dark)
	# Shoulders and arms.
	for sx in [-1.0, 1.0]:
		kit.box(Vector3(0.22, 0.16, 0.3), MeshKit.xf(Vector3(sx * 0.38, 1.12, 0), Vector3(0, 0, sx * -12.0)), dark)
		kit.cyl(0.07, 0.08, 0.5, 6, MeshKit.xf(Vector3(sx * 0.42, 0.8, -0.02), Vector3(-8, 0, sx * 6.0)), dark.lightened(0.08))
		kit.box(Vector3(0.13, 0.13, 0.13), MeshKit.xf(Vector3(sx * 0.44, 0.52, -0.05)), dark)
	# Backpack.
	kit.box(Vector3(0.36, 0.42, 0.16), MeshKit.xf(Vector3(0, 0.95, 0.33)), dark.lightened(0.05))
	# Head.
	kit.frustum(MeshKit.xf(Vector3(0, 1.3, 0)), Vector2(0.25, 0.23), Vector2(0.22, 0.2), 0.36, Vector2.ZERO, body.lightened(0.03))
	kit.box(Vector3(0.1, 0.1, 0.12), MeshKit.xf(Vector3(0, 1.26, 0)), dark)
	kit.cyl(0.015, 0.015, 0.28, 5, MeshKit.xf(Vector3(0.12, 1.8, 0.1)), dark)
	var mi := MeshInstance3D.new()
	mi.mesh = kit.commit()
	mi.material_override = Looks.solid()
	mi.set_meta("generated", true)
	add_child(mi)
	# Accent parts: visor, arrow on top of the head, antenna tip.
	var ak := MeshKit.new(rng, th)
	ak.face_jitter = 0.0
	ak.ao_h = 0.0
	var white := Color(1, 1, 1)
	ak.box(Vector3(0.4, 0.11, 0.05), MeshKit.xf(Vector3(0, 1.5, -0.225)), white)
	var y := 1.665
	ak.tri(Vector3(0, y, -0.21), Vector3(-0.12, y, 0.02), Vector3(0.12, y, 0.02), white, Vector3.UP)
	ak.box(Vector3(0.06, 0.06, 0.06), MeshKit.xf(Vector3(0.12, 1.95, 0.1)), white)
	var ai := MeshInstance3D.new()
	ai.mesh = ak.commit()
	ai.material_override = Looks.accent()
	ai.set_meta("generated", true)
	add_child(ai)
