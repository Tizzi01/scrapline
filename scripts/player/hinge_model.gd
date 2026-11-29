extends Node3D
# Hinge the hero (hinge.glb, 24 bones, Idle and Run, faces -Z, 1.73 m), under Player > ModelPivot.
# Toon vertex-colour body, screen-space outline, swappable sword on WeaponSocket.R.

@export var model: PackedScene = preload("res://art/hero/hinge.glb")
@export_range(0.0, 2.0, 0.05) var outline_mult := 0.4   ## X theme outline_width (0.4 = ~1.5 px at 1920 tall).
@export_range(0.0, 1.0) var blend_smooth := 0.08          ## Seconds to follow the speed.
@export var run_speed_min := 0.75                         ## Run clip time scale at a slow jog.
@export var run_speed_max := 1.15                         ## ... and at full speed.
@export var sword: PackedScene = preload("res://art/hero/katana_A.glb")  ## Sword GLB, empty = rig's old sword.
@export_range(0.0, 0.5, 0.01) var tip_clearance := 0.1    ## Blade tip never goes lower than this (m).

const OUTLINE_SHADER := preload("res://art/hero/hinge_outline.gdshader")

var rig: Node3D
var anim: AnimationPlayer
var tree: AnimationTree
var body_mat: StandardMaterial3D
var outline: ShaderMaterial
var meshes: Array[MeshInstance3D] = []
var glow_mats: Array[BaseMaterial3D] = []   # Blade etc. (outlined too), the eyes are not.
var _target := 0.0
var _amount := 0.0
var _outline_state := -1

# ---- procedural swing (SwingPose solves the body, slasher feeds drive_swing every physics frame)
const BODY_OFF := 0.6        # Body faces this far (rad) left of the blade, right-hand slash.
var swing_pose: SwingPose
var swing_active := false    # Written by SwingPose.
var swing_w := 0.0           # 0 = pure animation .. 1 = full swing solve (written by SwingPose).
var swing_hold := false      # Facing held by the swing (PlayerVisual leaves the pivot alone).
var edge_axis := Vector3.LEFT       # Where the glowing edge faces, WeaponSocket.R space (measured).
var sword_axis := Vector3.FORWARD   # Sword direction in WeaponSocket.R space (measured from the mesh).
var blade_len := 0.9                # Grip to tip (m), measured (slasher sizes the trail with it).
var sword_node: Node3D              # The attached sword (null = the rig's old skinned one).
var sword_mats: Array[BaseMaterial3D] = []  # Its plain (outlined, toon) materials.


func _ready() -> void:
	# The rig is saved in hinge.tscn (so you see him in the editor). only swap it if `model` changed.
	rig = get_node_or_null("Rig") as Node3D
	var swap := rig != null and model != null and rig.scene_file_path != model.resource_path
	if swap:
		remove_child(rig)
		rig.queue_free()
		rig = null
	if rig == null:
		rig = model.instantiate() as Node3D
		rig.name = "Rig"
		add_child(rig)
		move_child(rig, 0)

	# Materials, anim tree, sword, swing solver.
	_make_materials()
	for n in rig.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		_merge_surfaces(mi)
		meshes.append(mi)
	anim = rig.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip in ["Idle", "Run"]:
		if anim.has_animation(clip):
			anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_make_tree()
	_attach_sword()
	_sync_outline(true)
	_make_swing()


# Hang `sword` on WeaponSocket.R (identity, the GLB is in that bone's space), hide the rig's own.
func _attach_sword() -> void:
	var sks := rig.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	var sk := sks[0] as Skeleton3D
	if sk.find_bone("WeaponSocket.R") < 0:
		return

	# Socket and sword are saved in hinge.tscn. keep them unless `sword` was changed.
	var ba := sk.get_node_or_null("SwordSocket") as BoneAttachment3D
	sword_node = ba.get_node_or_null("SwordModel") as Node3D if ba != null else null
	var want := sword.resource_path if sword != null else ""
	var have := sword_node.scene_file_path if sword_node != null else ""
	if sword_node != null and have != want:
		sword_node.get_parent().remove_child(sword_node)
		sword_node.queue_free()
		sword_node = null

	# The rig's own old sword only shows when there's no `sword`.
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) == "Sword":
			(mi as MeshInstance3D).visible = sword == null
	if sword == null:
		return

	# Make the socket / sword if missing.
	if ba == null:
		ba = BoneAttachment3D.new()
		ba.name = "SwordSocket"
		ba.bone_name = "WeaponSocket.R"
		sk.add_child(ba)
	if sword_node == null:
		sword_node = sword.instantiate() as Node3D
		sword_node.name = "SwordModel"
		sword_node.transform = Transform3D.IDENTITY
		ba.add_child(sword_node)

	# Plain surfaces get a toon copy of their material (outlined like the body).
	for n in sword_node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for si in mi.mesh.get_surface_count():
			var m := mi.get_active_material(si) as BaseMaterial3D
			if m == null:
				continue
			if m.emission_enabled:
				continue   # The cobalt edge and the white-hot line keep glowing as authored.
			var t := m.duplicate() as BaseMaterial3D
			t.set_meta("soft_roughness", t.roughness)
			mi.set_surface_override_material(si, t)
			sword_mats.append(t)


func _make_swing() -> void:
	var sks := rig.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	var sk := sks[0] as Skeleton3D
	sword_axis = _measure_sword(sk)

	# The SwingPose node is saved in hinge.tscn under the skeleton, make one if it's missing.
	swing_pose = sk.get_node_or_null("SwingPose") as SwingPose
	if swing_pose == null:
		swing_pose = SwingPose.new()
		swing_pose.name = "SwingPose"
		sk.add_child(swing_pose)
	swing_pose.hinge = self
	swing_pose.sword_axis_socket = sword_axis
	swing_pose.setup(sk, sword_axis, edge_axis)


# Sword's long axis in WeaponSocket.R space: socket to the farthest sword vertex.
func _measure_sword(sk: Skeleton3D) -> Vector3:
	var sock := sk.find_bone("WeaponSocket.R")
	if sock < 0:
		return Vector3.FORWARD

	# Attached sword: its vertices are already in socket space, origin = grip.
	if sword_node != null:
		var far := Vector3.UP
		var fd := -1.0
		for n in sword_node.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var xf := (sword_node.global_transform.affine_inverse() * mi.global_transform
					if mi.is_inside_tree() else mi.transform)
			for si in mi.mesh.get_surface_count():
				for v in (mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
					var w := xf * v
					if w.length_squared() > fd:
						fd = w.length_squared()
						far = w
		blade_len = sqrt(maxf(fd, 0.0))
		edge_axis = _measure_edge(far.normalized())
		return far.normalized()

	# The rig's old skinned sword, measured from the socket's rest pose.
	var rest := sk.get_bone_global_rest(sock)
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) != "Sword":
			continue
		var best := rest.origin
		var bd := -1.0
		var m := (mi as MeshInstance3D).mesh
		for si in m.get_surface_count():
			for v in (m.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				var d := v.distance_squared_to(rest.origin)
				if d > bd:
					bd = d
					best = v
		if bd > 0.0:
			blade_len = sqrt(bd)
			return (rest.basis.inverse() * (best - rest.origin)).normalized()
	return Vector3.FORWARD


# Slasher calls this every physics frame of a swing (and once with active = false after).
# Tip target (world), tan = its travel dir, off = body offset (world flat), drop/hop (m), hold = mode A.
func drive_swing(active: bool, tip: Vector3, tan: Vector3, off: Vector3, drop: float, hop: float,
		hold: bool, tune: SlashSettings) -> void:
	if swing_pose != null:
		swing_pose.drive(active, tip, tan, off, drop, hop, hold, tune)


func _make_materials() -> void:
	body_mat = StandardMaterial3D.new()
	body_mat.vertex_color_use_as_albedo = true
	body_mat.vertex_color_is_srgb = true
	body_mat.roughness = 0.7
	body_mat.metallic_specular = 0.3
	outline = ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	outline.set_shader_parameter("outline_color", JunkTheme.get_default().outline_color)


# All non-glowing surfaces of a mesh to one surface, material colour in the vertex colour.
func _merge_surfaces(mi: MeshInstance3D) -> void:
	var src := mi.mesh
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var C := PackedColorArray()
	var B := PackedInt32Array()
	var W := PackedFloat32Array()
	var I := PackedInt32Array()
	var glow := []
	var flags := 0

	# Gather: glowing surfaces kept aside, the rest appended into one set of arrays.
	for s in src.get_surface_count():
		var mat := mi.get_active_material(s)
		var a := src.surface_get_arrays(s)
		var bm := mat as BaseMaterial3D
		if bm != null and bm.emission_enabled:
			glow.append([a, mat])
			if not bm.resource_name.contains("eye"):
				glow_mats.append(bm)
			continue
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var base := V.size()
		V.append_array(v)
		N.append_array(a[Mesh.ARRAY_NORMAL])
		var col := bm.albedo_color if bm != null else Color(0.5, 0.5, 0.5)
		for i in v.size():
			C.append(col)
		if a[Mesh.ARRAY_BONES] != null:
			var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
			B.append_array(bones)
			W.append_array(a[Mesh.ARRAY_WEIGHTS])
			if bones.size() == v.size() * 8:
				flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for k in idx:
			I.append(k + base)

	# The merged body surface.
	var out := ArrayMesh.new()
	if not V.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = V
		arr[Mesh.ARRAY_NORMAL] = N
		arr[Mesh.ARRAY_COLOR] = C
		if not B.is_empty():
			arr[Mesh.ARRAY_BONES] = B
			arr[Mesh.ARRAY_WEIGHTS] = W
		arr[Mesh.ARRAY_INDEX] = I
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		out.surface_set_material(out.get_surface_count() - 1, body_mat)

	# Glowing surfaces go back on as they were.
	for g in glow:
		var ga: Array = g[0]
		var gf := (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
				if ga[Mesh.ARRAY_BONES] != null
				and (ga[Mesh.ARRAY_BONES] as PackedInt32Array).size()
				== (ga[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * 8
				else 0)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ga, [], {}, gf)
		out.surface_set_material(out.get_surface_count() - 1, g[1])
	mi.mesh = out
	for s in out.get_surface_count():
		mi.set_surface_override_material(s, null)


func _make_tree() -> void:
	# Saved in hinge.tscn (open it, select AnimationTree to see the blend). made here if missing.
	tree = get_node_or_null("AnimationTree") as AnimationTree
	if tree != null and tree.tree_root != null:
		tree.anim_player = tree.get_path_to(anim)
		tree.active = true
		_apply_blend()
		return
	if tree != null:
		remove_child(tree)
		tree.queue_free()

	# Idle / run blend, run gets a time scale.
	var bt := AnimationNodeBlendTree.new()
	var idle := AnimationNodeAnimation.new()
	idle.animation = &"Idle"
	var run := AnimationNodeAnimation.new()
	run.animation = &"Run"
	bt.add_node(&"idle", idle, Vector2(0, 0))
	bt.add_node(&"run", run, Vector2(0, 150))
	bt.add_node(&"speed", AnimationNodeTimeScale.new(), Vector2(200, 150))
	bt.add_node(&"blend", AnimationNodeBlend2.new(), Vector2(400, 50))
	bt.connect_node(&"speed", 0, &"run")
	bt.connect_node(&"blend", 0, &"idle")
	bt.connect_node(&"blend", 1, &"speed")
	bt.connect_node(&"output", 0, &"blend")

	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	tree.tree_root = bt
	add_child(tree)
	tree.anim_player = tree.get_path_to(anim)
	tree.active = true
	_apply_blend()


# 0 = idle, 1 = full run (PlayerVisual calls it).
func set_move_amount(ratio: float) -> void:
	_target = clampf(ratio, 0.0, 1.0)


func move_amount() -> float:
	return _amount


func _apply_blend() -> void:
	# Ease in so a slow start still looks like walking into a run, not sliding.
	var b := clampf(_amount * 1.6, 0.0, 1.0)
	tree.set(&"parameters/blend/blend_amount", b)
	tree.set(&"parameters/speed/scale", lerpf(run_speed_min, run_speed_max, _amount))


func _process(delta: float) -> void:
	_amount = lerpf(_amount, _target, 1.0 - exp(-delta / maxf(0.001, blend_smooth)))
	if absf(_amount - _target) < 0.001:
		_amount = _target
	_apply_blend()
	_sync_outline(false)


# Edge side in WeaponSocket.R space: plain steel centre to glowing edge centre, square to the blade.
func _measure_edge(axis: Vector3) -> Vector3:
	var glow := Vector3.ZERO
	var gn := 0
	var steel := Vector3.ZERO
	var sn := 0
	for n in sword_node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var xf := (sword_node.global_transform.affine_inverse() * mi.global_transform
				if mi.is_inside_tree() else mi.transform)
		for si in mi.mesh.get_surface_count():
			var m := mi.get_active_material(si) as BaseMaterial3D
			for v in (mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				var p := xf * v
				if p.dot(axis) < blade_len * 0.3:
					continue   # The hilt.
				if m != null and m.emission_enabled:
					glow += p
					gn += 1
				else:
					steel += p
					sn += 1

	# No glow or no steel: just pick a side.
	if gn == 0 or sn == 0:
		return axis.cross(Vector3.FORWARD).normalized()
	var e := glow / gn - steel / sn
	e -= axis * e.dot(axis)
	return e.normalized() if e.length() > 1e-4 else axis.cross(Vector3.FORWARD).normalized()


# Outline width in screen px from the theme / slider world width, for the current camera.
func outline_px() -> float:
	var w := Looks.outline_width() * outline_mult
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var vh := float(get_viewport().size.y) if is_inside_tree() else 1920.0
	if cam == null:
		return w * vh / 15.0
	var d := maxf(1.0, cam.global_position.distance_to(global_position + Vector3(0, 0.9, 0)))
	var view_h := 2.0 * d * tan(deg_to_rad(cam.fov) * 0.5)
	return w * vh / view_h


func _sync_outline(force: bool) -> void:
	var on := 1 if Looks.outline_on else 0
	if force or on != _outline_state:
		_outline_state = on

		# Body: toon and outline, or soft without.
		if Looks.outline_on:
			body_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			body_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			body_mat.roughness = 0.25
		else:
			body_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
			body_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			body_mat.roughness = 0.7
		body_mat.next_pass = outline if Looks.outline_on else null
		for g in glow_mats:
			g.next_pass = outline if Looks.outline_on else null

		# Sword: same switch, back to its own roughness.
		for m in sword_mats:
			if Looks.outline_on:
				m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				m.roughness = 0.25
			else:
				m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
				m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
				m.roughness = m.get_meta("soft_roughness", 0.5)
			m.next_pass = outline if Looks.outline_on else null
	outline.set_shader_parameter("outline_px", outline_px())
