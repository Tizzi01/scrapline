@tool
extends Node3D
## A flat oil puddle on the ground (modelled decal): glossy black centre, a wet-dirt halo with drops,.
## And one pale highlight sliver (light drawn as a shape). No collision, you walk through it.

@export var radius := 1.0:
	set(v):
		radius = v
		_rebuild()
@export var stretch := 1.4: ## Longer along local X.
	set(v):
		stretch = v
		_rebuild()
@export var variation := 0:
	set(v):
		variation = v
		_rebuild()
@export var palette: JunkTheme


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
	rng.seed = variation if variation != 0 else hash(Vector2i(roundi(position.x * 10.0), roundi(position.z * 10.0)))
	# Modelled puddle (res://art/props/ground_decals.glb, two shapes), scaled to radius and stretch.
	var v := "a" if rng.randf() < 0.5 else "b"
	var k := sqrt((stretch * stretch + 1.0) * 0.5)
	var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)) * Basis.from_scale(Vector3(radius * stretch / k, 1.0, radius / k)), Vector3.ZERO)
	var cols := PropArt.palette(th, th.oil, th.oil)
	cols[PropArt.DIRT] = th.dirt_dark.lerp(th.ground_b, 0.35)
	cols[PropArt.CONCRETE] = th.oil.lerp(th.concrete, 0.55)
	# Halo and oil in ONE mesh with the glossy oil material (the wet dirt halo shines a little too).
	var oil := MeshKit.new(rng)
	oil.ao_h = 0.0
	oil.face_jitter = 0.0
	PropArt.add(oil, "ground_decals", v + "_halo", xf, cols, 0.0, th)
	PropArt.add(oil, "ground_decals", v + "_oil", xf, cols, 0.0, th)
	_add(oil.commit(), Looks.oil())


func _add(m: Mesh, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("generated", true)
	add_child(mi)
