@tool
extends Node3D
# Flat oil puddle: one glossy blob with sheen, glint and wet rim, plus a couple of drops.
# Look is art/shaders/oil.gdshader (theme group "Oil puddles"), no collision, one draw call.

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
@export_range(0.0, 0.3) var wobble := 0.12: ## How far the edge bulges (0 = an ellipse).
	set(v):
		wobble = v
		_rebuild()
@export_range(0, 4) var drops := 2: ## Small drops next to the puddle.
	set(v):
		drops = v
		_rebuild()
@export var palette: JunkTheme

const SEGS := 48
const RINGS := [0.0, 0.35, 0.62, 0.8, 0.9, 0.96, 1.0]
const LIFT := 0.014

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
	MeshKit.new()  # Makes sure the front-face winding is measured.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Stretch it but keep the average size at radius.
	var k := sqrt((stretch * stretch + 1.0) * 0.5)
	var sx := radius * stretch / k
	var sz := radius / k

	# Wobbly edge = 3 sines with random phases.
	var ph := [rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU)]
	var shape := func(a: float) -> float:
		return 1.0 + wobble * (
			0.8 * sin(2.0 * a + ph[0]) + 0.55 * sin(3.0 * a + ph[1]) + 0.25 * sin(5.0 * a + ph[2])
		)
	_blob(st, Vector2.ZERO, Vector2(sx, sz), shape, th.oil_rim_width, true)

	# Drops just outside the rim.
	for i in drops:
		var a := rng.randf_range(0.0, TAU)
		var dr := radius * rng.randf_range(0.07, 0.13)
		var e: float = (
			shape.call(a) * (1.0 + th.oil_rim_width) + dr / radius * 1.6 + rng.randf_range(0.05, 0.25)
		)
		var at := Vector2(cos(a) * sx * e, sin(a) * sz * e)
		var dsize := Vector2(dr, dr * rng.randf_range(0.75, 1.0))
		_blob(st, at, dsize, func(_a: float) -> float: return 1.0, th.oil_rim_width * 1.6, false)

	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Oil"
	mesh_instance.mesh = st.commit()
	mesh_instance.material_override = Looks.oil()
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_instance.set_meta("generated", true)
	add_child(mesh_instance)


# One blob: rings of verts from the centre to the oil edge (UV.x = 1), then the wet rim.
func _blob(st: SurfaceTool, at: Vector2, size: Vector2, shape: Callable, rim_w: float, main: bool) -> void:
	var rings: Array = RINGS.duplicate()
	rings.append(1.0 + rim_w)
	var col := Color(1, 1 if main else 0, 0, 1)

	# Points per ring.
	var pts := []   # [ring][seg] to [pos, uv, uv2].
	for t in rings:
		var row := []
		for i in SEGS + 1:
			var a := TAU * float(i) / SEGS
			var f: float = shape.call(a) * float(t)
			var q := Vector2(cos(a) * f, sin(a) * f)
			var p := Vector3(at.x + q.x * size.x, LIFT, at.y + q.y * size.y)
			var uv2 := (
				(Vector2(p.x, p.z) - at) / maxf(0.001, radius) if main
				else q * size / maxf(0.001, radius)
			)
			row.append([p, Vector2(float(t), float(i) / SEGS), uv2])
		pts.append(row)

	# Stitch rings into tris, the centre ring is one fan.
	for r in rings.size() - 1:
		for i in SEGS:
			var a: Array = pts[r][i]
			var b: Array = pts[r][i + 1]
			var c: Array = pts[r + 1][i + 1]
			var d: Array = pts[r + 1][i]
			if r > 0:
				_tri(st, a, b, c, col)
			_tri(st, a, c, d, col)


func _tri(st: SurfaceTool, a: Array, b: Array, c: Array, col: Color) -> void:
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	var pc: Vector3 = c[0]
	if (pb - pa).cross(pc - pa).length_squared() < 1e-12:
		return  # Skip degenerate.

	# Face up whatever Godot's front-face winding is (MeshKit measures it).
	var up := (pb - pa).cross(pc - pa).dot(Vector3.UP) > 0.0
	var order := [a, b, c] if (up == (MeshKit._wind > 0)) else [a, c, b]
	for v in order:
		st.set_color(col)
		st.set_normal(Vector3.UP)
		st.set_uv(v[1])
		st.set_uv2(v[2])
		st.add_vertex(v[0])
