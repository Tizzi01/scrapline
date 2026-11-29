extends Node3D
## Hinge, the hero (res://art/hero/hinge.glb: 24 bones, clips Idle and Run, faces -Z, 1.73 m).
## Instanced by Player > ModelPivot (Player.model_scene = res://scenes/models/hinge.tscn).
## - set_move_amount(ratio) blends Idle -> Run by speed (PlayerVisual calls it every frame).
## - Materials: the GLB's colours go into ONE toon vertex-colour surface per mesh (same toon shading
## As the props, few draw calls). Glowing parts (eyes, blade) keep their emissive GLB materials.
## - Outline: art/hero/hinge_outline.gdshader (screen-space px) as next_pass. Its width follows the
## Theme outline width (and the LINE WIDTH slider): world width * outline_mult, turned into pixels.
## For the current camera, so it stays consistent with the props. OUTLINE OFF hides it.
## - The sword is skinned to the same skeleton (WeaponSocket.R), so it stays in the hand.

@export var model: PackedScene = preload("res://art/hero/hinge.glb")
@export_range(0.0, 2.0, 0.05) var outline_mult := 0.4   ## X theme outline_width (0.4 = about 1.5 px on a 1920 px tall screen).
@export_range(0.0, 1.0) var blend_smooth := 0.08          ## Seconds to follow the speed.
@export var run_speed_min := 0.75                         ## Run clip time scale at a slow jog.
@export var run_speed_max := 1.15                         ## ... and at full speed.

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
	_sync_outline(true)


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
	outline.set_shader_parameter("outline_px", outline_px())
