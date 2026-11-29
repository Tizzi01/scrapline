@tool
extends Node3D
# Filler junk outside the fence: bales and tyre stacks, one MultiMesh each, no collision.
# Strip runs along local +X, `depth` deep toward local -Z.

@export var length := 30.0:
	set(v):
		length = v
		_rebuild()
@export var depth := 6.0:
	set(v):
		depth = v
		_rebuild()
@export var bales := 14:
	set(v):
		bales = v
		_rebuild()
@export var tires := 10:
	set(v):
		tires = v
		_rebuild()
@export_range(0.0, 1.0) var darken := 0.25: ## Outside elements sits a part darker (depth by value).
	set(v):
		darken = v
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
	rng.seed = variation if variation != 0 else hash(name) + 7

	# One bale mesh in white-ish so per-instance colour tints it.
	var bk := MeshKit.new(rng, th)
	var white := JunkTheme.new()
	white.paints = PackedColorArray([Color(1, 1, 1), Color(0.9, 0.9, 0.88), Color(0.8, 0.8, 0.78)])
	white.rust = Color(0.85, 0.85, 0.85)
	BaleStack.bale_parts(bk, Transform3D(), 1.35, rng, white, 0.3)

	# Two-tyre stack, also white.
	var tk := MeshKit.new(rng, th)
	var tcols := PropArt.palette(white, Color(1, 1, 1), Color(1, 1, 1))
	tcols[PropArt.RUBBER] = Color(1, 1, 1)
	for i in 2:
		var tb := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * 0.45)
		var pos := Vector3(rng.randf_range(-0.05, 0.05), i * 0.235, rng.randf_range(-0.05, 0.05))
		var part := "tyre" if i == 0 else "tyre_worn"
		PropArt.add(tk, "tyre", part, Transform3D(tb, pos), tcols, 0.0, white)

	# Per-instance colours, darkened.
	var k := 1.0 - darken
	var bale_col := func(c_rng: RandomNumberGenerator) -> Color:
		var c := th.paint(c_rng) if c_rng.randf() > 0.35 else th.rust
		c = JunkTheme.vary(c, c_rng, 0.12)
		return Color(c.r * k, c.g * k, c.b * k)
	var tire_col := func(c_rng: RandomNumberGenerator) -> Color:
		var c := JunkTheme.vary(th.rubber, c_rng, 0.2)
		return Color(c.r * k, c.g * k, c.b * k)

	_multi(bk.commit(), bales, rng, bale_col)
	_multi(tk.commit(), tires, rng, tire_col)


# Scatter and copies of mesh over the strip.
func _multi(mesh: Mesh, n: int, rng: RandomNumberGenerator, colour: Callable) -> void:
	if n <= 0:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	for i in n:
		var p := Vector3(rng.randf_range(-length * 0.5, length * 0.5), 0.0, -rng.randf_range(0.3, depth))
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU))
		mm.set_instance_transform(i, Transform3D(b, p))
		mm.set_instance_color(i, colour.call(rng))

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Looks.solid()
	# No shadows, it's dark out there anyway (saves a draw call).
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.set_meta("generated", true)
	add_child(mmi)
