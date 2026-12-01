@tool
class_name JunkProp
extends Node3D
# base for every junkyard prop, each prop is its own scene in res://props/
# rebuilds mesh + collision from its exports, colours come from the theme

@export var palette: JunkTheme: ## empty = res://themes/junkyard.tres
	set(v):
		palette = v
		_changed()
@export var variation := 0: ## 0 = picked from the position, so copies differ
	set(v):
		variation = v
		_changed()
@export_range(0.0, 1.0) var rust := 0.4:
	set(v):
		rust = v
		_changed()
@export var tint := Color(1, 1, 1, 1): ## multiplies the main colour
	set(v):
		tint = v
		_changed()
@export var pushable := false:
	set(v):
		pushable = v
		_changed()
@export_range(0.0, 2.0) var ground_stain := 1.0 ## how much the ground darkens under it (0 = none)
@export_range(0.0, 2.0, 0.05) var outline_scale := 1.0: ## multiplies the theme outline width
	set(v):
		outline_scale = v
		_changed()

var body: CollisionObject3D
var mesh_instance: MeshInstance3D
var _built := false


func _ready() -> void:
	if _chapter_builds_me():
		return  # the chapter builds props in slices during the loading screen
	rebuild()


# true in the game while our chapter is still loading (it calls rebuild() on us itself)
func _chapter_builds_me() -> bool:
	if Engine.is_editor_hint():
		return false
	var n := get_parent()
	while n != null:
		if n is JunkyardChapter:
			return not (n as JunkyardChapter).is_built
		n = n.get_parent()
	return false


func _changed() -> void:
	if _built and is_inside_tree():
		rebuild()


func theme_res() -> JunkTheme:
	return palette if palette != null else JunkTheme.get_default()


func make_rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	if variation != 0:
		r.seed = variation
	else:
		# seed from the position (10 cm grid) + name
		var p := position
		var cell := Vector3i(roundi(p.x * 10.0), roundi(p.y * 10.0), roundi(p.z * 10.0))
		r.seed = hash(cell) + hash(name)
	return r


func main_col(c: Color) -> Color:
	return Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, 1.0)


# ---- overrides

# fill `kit` with parts and `shapes` with [Shape3D, Transform3D] pairs
func _build(_kit: MeshKit, _shapes: Array, _rng: RandomNumberGenerator, _th: JunkTheme) -> void:
	pass


# true if this prop can be a RigidBody3D
func can_push() -> bool:
	return false


# false for low props, their shadow is too small to matter (saves a draw call)
func casts_shadow() -> bool:
	return true


func push_mass() -> float:
	return 15.0


# radius of the ground stain under the prop
func footprint() -> float:
	return 0.8


# ---- build

func rebuild() -> void:
	for c in get_children():
		if c.has_meta("generated"):
			remove_child(c)
			c.queue_free()

	# mesh parts + shapes from the prop
	var th := theme_res()
	var rng := make_rng()
	var kit := MeshKit.new(rng, th)
	kit.outline_mult = outline_scale
	var shapes := []
	_build(kit, shapes, rng, th)

	# body, rigid only if pushable and the prop allows it
	var rigid := pushable and can_push()
	if rigid:
		var rb := RigidBody3D.new()
		rb.mass = push_mass()
		rb.linear_damp = 3.0
		rb.angular_damp = 4.0
		rb.axis_lock_angular_x = true
		rb.axis_lock_angular_z = true
		rb.can_sleep = true
		var pm := PhysicsMaterial.new()
		pm.friction = 0.3
		rb.physics_material_override = pm
		body = rb
	else:
		body = StaticBody3D.new()
	body.name = "Body"
	body.set_meta("generated", true)
	body.add_to_group("solid")
	if rigid:
		body.add_to_group("pushable")
	add_child(body)

	# the one mesh
	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = kit.commit()
	mesh_instance.material_override = Looks.solid()
	if not casts_shadow():
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh_instance)
	_extra_meshes(body, rng, th)

	# collision
	for s in shapes:
		var cs := CollisionShape3D.new()
		cs.shape = s[0]
		cs.transform = s[1]
		body.add_child(cs)
	_built = true


# override to add meshes with other materials (lamp glass, oil)
func _extra_meshes(_parent: Node3D, _rng: RandomNumberGenerator, _th: JunkTheme) -> void:
	pass


# ---- helpers for the prop scripts

# pour a modelled part (res://art/props/<file>.glb) into the kit with our rust + theme
func art(kit: MeshKit, file: String, part: String, xf: Transform3D, cols: PackedColorArray) -> void:
	PropArt.add(kit, file, part, xf, cols, rust, theme_res())


# slot palette: tinted main colour + a second paint
func art_palette(th: JunkTheme, main: Color, paint2: Color) -> PackedColorArray:
	return PropArt.palette(th, main_col(main), paint2)


# box shape that fits an AABB, shrunk by `inset` on x / z so the outline hugs it
static func aabb_shape(box: AABB, inset := 0.04) -> Array:
	var s := BoxShape3D.new()
	var sx := maxf(0.1, box.size.x - inset * 2.0)
	var sz := maxf(0.1, box.size.z - inset * 2.0)
	s.size = Vector3(sx, box.size.y, sz)
	return [s, Transform3D(Basis(), box.get_center())]


static func box_shape(size: Vector3, center: Vector3, yaw_deg := 0.0) -> Array:
	var s := BoxShape3D.new()
	s.size = size
	return [s, Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), center)]


static func cyl_shape(r: float, h: float, center: Vector3) -> Array:
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	return [s, Transform3D(Basis(), center)]
