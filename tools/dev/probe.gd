extends SceneTree
# Dev probe: engine classes and rig numbers. Godot --headless --path . -s res://tools/dev/probe.gd.
func _init() -> void:
	# Which IK classes this engine has.
	for c in [
		"TwoBoneIK3D", "FABRIK3D", "CCDIK3D", "LookAtModifier3D",
		"AimModifier3D", "JacobianIK3D", "SplineIK3D"
	]:
		print(c, " ", ClassDB.class_exists(c))

	# Hinge rest pose of the bones we care about.
	var root := (load("res://art/hero/hinge.glb") as PackedScene).instantiate()
	var sk := root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	print("sk xf ", sk.transform, " path ", root.get_path_to(sk))
	for b in [
		"Root", "Hips", "UpperArm.R", "LowerArm.R", "Hand.R", "WeaponSocket.R",
		"UpperLeg.L", "LowerLeg.L", "Foot.L", "Head", "Chest"
	]:
		var i := sk.find_bone(b)
		print(b, " ", sk.get_bone_global_rest(i).origin, " basisY ", sk.get_bone_global_rest(i).basis.y)

	# Katana surfaces: emission, vertex count, centroid.
	var k := (load("res://art/hero/katana_A.glb") as PackedScene).instantiate()
	for n in k.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			var m := mi.get_active_material(si) as BaseMaterial3D
			var v: PackedVector3Array = mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			var c := Vector3.ZERO
			for p in v: c += p
			print(
				"katana ", mi.name, " surf ", si, " emis ", m.emission_enabled if m else null,
				" n ", v.size(), " centroid ", c / max(1, v.size()), " xf ", mi.transform.origin
			)
	quit()
