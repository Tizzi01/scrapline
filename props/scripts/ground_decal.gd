@tool
extends Node3D
# Flat ground decal from ground_decals.glb: oily stain, drip trail or tyre tracks.
# Ground material (matte, no outline), no collision, no shadow, one draw call.

@export_enum("stain_a", "stain_b", "tracks") var kind := "stain_a":
	set(v):
		kind = v
		_rebuild()
@export_range(0.2, 4.0) var size := 1.0: ## Scale (tracks: 1 = 4 m long, 1.6 m gauge).
	set(v):
		size = v
		_rebuild()
@export_range(0.0, 1.0) var strength := 0.6: ## 0 = same as the ground, 1 = full dark dirt.
	set(v):
		strength = v
		_rebuild()
@export var variation := 0:
	set(v):
		variation = v
		_rebuild()
@export var palette: JunkTheme

var mesh_instance: MeshInstance3D


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for c in get_children():
		if c.has_meta("generated"):
			remove_child(c)
			c.queue_free()
	var th := palette if palette != null else JunkTheme.get_default()
	var rng := RandomNumberGenerator.new()
	rng.seed = (
		variation if variation != 0
		else hash(Vector2i(roundi(position.x * 10.0), roundi(position.z * 10.0)))
	)

	# Dirt colour between ground and dark dirt.
	var cols := PropArt.palette(th, th.dirt_dark, th.dirt_dark)
	cols[PropArt.DIRT] = th.ground_b.lerp(th.dirt_dark, strength)
	var kit := MeshKit.new(rng)
	kit.ao_h = 0.0
	kit.face_jitter = 0.0

	# Stains get a random turn, tracks keep the node's direction.
	var b := Basis.from_scale(Vector3.ONE * size)
	if kind != "tracks":
		b = Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * b
	PropArt.add(kit, "ground_decals", kind, Transform3D(b, Vector3.ZERO), cols, 0.0, th)

	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Decal"
	mesh_instance.mesh = kit.commit()
	mesh_instance.material_override = Looks.ground()
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_instance.set_meta("generated", true)
	add_child(mesh_instance)
