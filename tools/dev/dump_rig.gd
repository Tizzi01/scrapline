extends SceneTree
# Dev: prints HINGE's bones (name, parent, rest pos), meshes and animation tracks.
# Godot --headless --path . -s res://tools/dev/dump_rig.gd.
func _init() -> void:
	var ps := load("res://art/hero/hinge.glb") as PackedScene
	var root := ps.instantiate()

	# Bones.
	var sk := root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	print("skeleton path: ", root.get_path_to(sk))
	for i in sk.get_bone_count():
		var r := sk.get_bone_global_rest(i)
		print("%d %s parent=%d pos=%s" % [i, sk.get_bone_name(i), sk.get_bone_parent(i), r.origin])

	# Meshes.
	for n in root.find_children("*", "MeshInstance3D", true, false):
		print("mesh ", n.name, " aabb=", (n as MeshInstance3D).get_aabb())

	# Clips.
	var ap := root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for a in ap.get_animation_list():
		var an := ap.get_animation(a)
		print("anim ", a, " len=", an.length, " tracks=", an.get_track_count())
	root.free()
	quit()
