extends Node3D
## Hinge, the hero (res://art/hero/hinge.glb: 24 bones, clips Idle and Run, faces -Z, 1.73 m).
## Instanced by Player > ModelPivot (Player.model_scene = res://scenes/models/hinge.tscn).
## - set_move_amount(ratio) blends Idle -> Run by speed (PlayerVisual calls it every frame).
## - Materials: the GLB's colours go into ONE toon vertex-colour surface per mesh (same toon shading
## As the props, few draw calls). Glowing parts (eyes, blade) keep their emissive GLB materials.
## - Outline: art/hero/hinge_outline.gdshader (screen-space px) as next_pass. Its width follows the
## Theme outline width (and the LINE WIDTH slider): world width * outline_mult, turned into pixels.
## For the current camera, so it stays consistent with the props. OUTLINE OFF hides it.
## - THE SWORD is swappable: `sword` (a GLB authored in WeaponSocket.R bone space: origin = grip,
## +Y = blade) hangs under a BoneAttachment3D on WeaponSocket.R with an identity transform. The.
## Rig's own old Sword mesh is hidden. Default: KAGE (art/hero/katana_A.glb). Its plain surfaces get.
## The toon look and the body outline; its glowing edge and white-hot line keep their emission.
## Leave `sword` empty to show the rig's old sword again.
## - Long blades: SwingPose lifts the hand a little whenever the animation would put the tip below
## `tip_clearance` (the Run clip dips a 1 m blade into the ground), never shortening the blade.

@export var model: PackedScene = preload("res://art/hero/hinge.glb")
@export_range(0.0, 2.0, 0.05) var outline_mult := 0.4   ## X theme outline_width (0.4 = about 1.5 px on a 1920 px tall screen).
@export_range(0.0, 1.0) var blend_smooth := 0.08          ## Seconds to follow the speed.
@export var run_speed_min := 0.75                         ## Run clip time scale at a slow jog.
@export var run_speed_max := 1.15                         ## ... and at full speed.
@export var sword: PackedScene = preload("res://art/hero/katana_A.glb")  ## THE SWORD (any GLB in WeaponSocket.R space). Empty = the rig's old sword.
@export_range(0.0, 0.5, 0.01) var tip_clearance := 0.1    ## The blade tip never goes lower than this above the ground (m).

const OUTLINE_SHADER := preload("res://art/hero/hinge_outline.gdshader")

var rig: Node3D
var anim: AnimationPlayer
var tree: AnimationTree
var body_mat: StandardMaterial3D
var outline: ShaderMaterial
var meshes: Array[MeshInstance3D] = []
var glow_mats: Array[BaseMaterial3D] = []   ## Blade etc. (outlined too); the eyes are not.
var _target := 0.0
var _amount := 0.0
var _outline_state := -1

# ---- procedural swing (SwingPose reads these; Slasher feeds set_swing every frame)
const BODY_OFF := 0.6        ## The body faces this far (rad) to the left of the blade: a right-hand slash.
var swing_pose: SwingPose
var swing_active := false
var swing_w := 0.0           ## 0 = pure animation .. 1 = full swing pose.
var swing_body_yaw := 0.0    ## World yaw the whole body (ModelPivot) turns to.
var chest_yaw := 0.0
var arm_yaw := 0.0
var head_yaw := 0.0
var cloth := 0.0
var lean := 0.0
var twist_k := 1.0
var _blade := 0.0
var _omega := 0.0
var _tune: SlashSettings
var _body_v := 0.0
var _lead := 0.0
var _lead_v := 0.0
var _arm_v := 0.0
var _cloth_v := 0.0
var sword_axis := Vector3.FORWARD   ## The sword's direction in WeaponSocket.R space (measured from the mesh).
var blade_len := 0.9                ## Grip to tip (m), measured from the mesh (Slasher sizes the trail with it).
var sword_node: Node3D              ## The attached sword (null = the rig's old skinned one).
var sword_mats: Array[BaseMaterial3D] = []  ## Its plain (outlined, toon) materials.


func _ready() -> void:
	rig = model.instantiate() as Node3D
	rig.name = "Rig"
	add_child(rig)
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


## Hang `sword` on WeaponSocket.R (identity: the GLB is authored in that bone's space) and hide the.
## Rig's own sword. Plain surfaces get a toon copy of their material (outlined like the body).
func _attach_sword() -> void:
	if sword == null:
		return
	var sks := rig.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	var sk := sks[0] as Skeleton3D
	if sk.find_bone("WeaponSocket.R") < 0:
		return
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) == "Sword":
			(mi as MeshInstance3D).visible = false
	var ba := BoneAttachment3D.new()
	ba.name = "SwordSocket"
	ba.bone_name = "WeaponSocket.R"
	sk.add_child(ba)
	sword_node = sword.instantiate() as Node3D
	sword_node.name = "SwordModel"
	sword_node.transform = Transform3D.IDENTITY
	ba.add_child(sword_node)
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
	swing_pose = SwingPose.new()
	swing_pose.name = "SwingPose"
	swing_pose.hinge = self
	swing_pose.sword_axis_socket = sword_axis
	sk.add_child(swing_pose)
	swing_pose.setup(sk, sword_axis)


## The sword's long axis in WeaponSocket.R space: from the socket to the farthest sword vertex.
func _measure_sword(sk: Skeleton3D) -> Vector3:
	var sock := sk.find_bone("WeaponSocket.R")
	if sock < 0:
		return Vector3.FORWARD
	if sword_node != null:
		# The attached sword's vertices are already in socket space: origin = grip.
		var far := Vector3.UP
		var fd := -1.0
		for n in sword_node.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var xf := sword_node.global_transform.affine_inverse() * mi.global_transform if mi.is_inside_tree() else mi.transform
			for si in mi.mesh.get_surface_count():
				for v in (mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
					var w := xf * v
					if w.length_squared() > fd:
						fd = w.length_squared()
						far = w
		blade_len = sqrt(maxf(fd, 0.0))
		return far.normalized()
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


## Slasher calls this every frame. blade_yaw = world yaw of the blade (Player.facing convention),.
## Omega = how fast it turns (rad / s, signed). active = a stroke is on.
func set_swing(active: bool, blade_yaw: float, omega: float, tune: SlashSettings) -> void:
	if active and not swing_active and swing_w < 0.05:
		# Start from the current look, so the body visibly winds into the swing.
		var cur := global_transform.basis.z
		swing_body_yaw = atan2(cur.x, cur.z)
		chest_yaw = swing_body_yaw
		arm_yaw = swing_body_yaw - BODY_OFF
		head_yaw = swing_body_yaw
		_body_v = 0.0
		_arm_v = 0.0
	swing_active = active
	_blade = blade_yaw
	_omega = omega
	_tune = tune


func _spring(x: float, v: float, target: float, k: float, z: float, dt: float) -> Vector2:
	var e := wrapf(target - x, -PI, PI)
	v += (k * k * e - 2.0 * z * k * v) * dt
	return Vector2(x + v * dt, v)


func _swing_step(delta: float) -> void:
	var tune := _tune if _tune != null else SlashSettings.new()
	var want := 1.0 if swing_active else 0.0
	var rate := 18.0 if swing_active else 4.0
	swing_w = move_toward(swing_w, want, delta * rate)
	if swing_w <= 0.0:
		return
	twist_k = tune.body_twist
	var k := tune.body_speed
	var z := tune.settle
	var dt := minf(delta, 1.0 / 30.0)
	# Chest lead: ahead of the blade in the direction it is moving.
	var lead_t := clampf(_omega * 0.11, -0.85, 0.85) * tune.body_twist if swing_active else 0.0
	var l := _spring(_lead, _lead_v, lead_t, k * 1.4, z, dt)
	_lead = l.x
	_lead_v = l.y
	# Body (whole Hinge) follows the blade, a part slower, overshoots and settles.
	# (slower than the chest, so the waist visibly twists between hips and chest).
	var b := _spring(swing_body_yaw, _body_v, _blade + BODY_OFF, k * 0.6, z, dt)
	swing_body_yaw = wrapf(b.x, -PI, PI)
	_body_v = b.y
	chest_yaw = _blade + BODY_OFF + _lead
	# The sword arm trails the blade a touch and whips past it when the blade stops.
	var a := _spring(arm_yaw, _arm_v, _blade, k * 2.2, z * 0.8, dt)
	arm_yaw = wrapf(a.x, -PI, PI)
	_arm_v = a.y
	head_yaw = _blade + _lead * 0.6
	# Cloth lags behind the turn.
	var c := _spring(cloth, _cloth_v, clampf(-_body_v * 0.09, -0.9, 0.9) * tune.cloth_lag, 11.0, 0.25, dt)
	cloth = c.x
	_cloth_v = c.y
	lean = clampf(absf(_omega) * 0.05, 0.0, 1.0)


func _make_materials() -> void:
	body_mat = StandardMaterial3D.new()
	body_mat.vertex_color_use_as_albedo = true
	body_mat.vertex_color_is_srgb = true
	body_mat.roughness = 0.7
	body_mat.metallic_specular = 0.3
	outline = ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	outline.set_shader_parameter("outline_color", JunkTheme.get_default().outline_color)


## All non-glowing surfaces of a mesh to one surface with the material colour in the vertex colour.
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
	for g in glow:
		var ga: Array = g[0]
		var gf := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if ga[Mesh.ARRAY_BONES] != null and (ga[Mesh.ARRAY_BONES] as PackedInt32Array).size() == (ga[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * 8 else 0
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ga, [], {}, gf)
		out.surface_set_material(out.get_surface_count() - 1, g[1])
	mi.mesh = out
	for s in out.get_surface_count():
		mi.set_surface_override_material(s, null)


func _make_tree() -> void:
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


## 0 = idle, 1 = full run (called by PlayerVisual).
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
	_swing_step(delta)


## Outline width in screen pixels from the theme / slider world width, for the current camera.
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
