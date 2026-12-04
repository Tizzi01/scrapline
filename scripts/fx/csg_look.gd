@tool
class_name CsgLook
extends JunkProp
# csg kids get baked into one toon mesh then hidden

@export var face_names: PackedStringArray = ["Face"]
@export var face_color := Color(0.86, 0.82, 0.72)
@export var dark_names: PackedStringArray = ["Dial"]   # these get steel_dark


func footprint() -> float:
	return 0.35


func _build(kit: MeshKit, shapes: Array, rng: RandomNumberGenerator, th: JunkTheme) -> void:
	var steel := main_col(JunkTheme.vary(th.steel, rng))
	var dark := main_col(th.steel_dark)

	kit.use_low = rust > 0.0
	kit.low_col = th.rust_dark
	kit.low_h = 0.5 * rust

	for c in get_children():
		if not (c is CSGShape3D) or c.has_meta("generated"):
			continue
		var col := steel
		if face_names.has(String(c.name)):
			col = face_color
		elif dark_names.has(String(c.name)):
			col = dark
		_pour(kit, shapes, c, col)
		c.visible = false


func _pour(kit: MeshKit, shapes: Array, c: Node3D, col: Color) -> void:
	var xf := c.transform

	if c is CSGCylinder3D:
		var cy := c as CSGCylinder3D
		var top := 0.0 if cy.cone else cy.radius
		kit.cyl(cy.radius, top, cy.height, cy.sides, xf, col)
		var s := CylinderShape3D.new()
		s.radius = cy.radius
		s.height = cy.height
		shapes.append([s, xf])

	elif c is CSGBox3D:
		var bx := c as CSGBox3D
		kit.box(bx.size, xf, col)
		var s := BoxShape3D.new()
		s.size = bx.size
		shapes.append([s, xf])

	elif c is CSGSphere3D:
		var sp := c as CSGSphere3D
		var m := SphereMesh.new()
		m.radius = sp.radius
		m.height = sp.radius * 2.0
		m.radial_segments = sp.radial_segments
		m.rings = sp.rings
		kit.prim(m, xf, col)
		var s := SphereShape3D.new()
		s.radius = sp.radius
		shapes.append([s, xf])
