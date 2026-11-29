class_name ShaderWarm
extends RefCounted
# Shader warm-up behind the loading screen, so goo / trail / flash don't hitch the first time.
# Draws one small mesh per material, a few per frame, and reports real progress.


static func materials() -> Array[Material]:
	var out: Array[Material] = [
		Looks.solid(), Looks.ground(), Looks.oil(), Looks.accent(), Looks.lamp(),
		GooFx.drop_material(), GooFx.splat_material(), SlashTrail.material(),
		CyborgDummy.glow_material(), CyborgDummy.flash_material(), Slasher.impact_material(),
		ClangFx.spark_material(), ClangFx.star_material(),
	]

	# Ring and stroke line only expose their shaders.
	var ring := ShaderMaterial.new()
	ring.shader = SwingRing.shader()
	out.append(ring)
	var line := ShaderMaterial.new()
	line.shader = StrokeLine.shader()
	out.append(line)
	return out


# Await this, progress(v) gets values from `from` to `to`.
static func run(host: Node3D, cam: Camera3D, progress: Callable, from: float, to: float,
		per_frame := 3) -> void:
	var mats := materials()

	# Holder 6 m in front of the camera.
	var holder := Node3D.new()
	holder.name = "ShaderWarm"
	host.add_child(holder)
	if cam != null:
		var fwd := -cam.global_transform.basis.z
		holder.global_position = cam.global_position + fwd * 6.0
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.4

	# A few materials per frame.
	var i := 0
	while i < mats.size():
		for k in per_frame:
			if i >= mats.size():
				break
			var mi := MeshInstance3D.new()
			mi.mesh = box
			mi.material_override = mats[i]
			mi.position = Vector3((k - 1) * 0.5, 0, 0)
			holder.add_child(mi)
			i += 1

		# Two frames: the colour pass and the shadow pass both compile.
		await host.get_tree().process_frame
		await host.get_tree().process_frame
		for c in holder.get_children():
			c.queue_free()
		if progress.is_valid():
			progress.call(lerpf(from, to, float(i) / mats.size()))

	# Particles use their own draw path: one tiny burst.
	var p := CPUParticles3D.new()
	p.mesh = GooFx.drop_mesh()
	p.amount = 4
	p.lifetime = 0.2
	p.one_shot = true
	holder.add_child(p)
	p.emitting = true
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	holder.queue_free()
	if progress.is_valid():
		progress.call(to)
