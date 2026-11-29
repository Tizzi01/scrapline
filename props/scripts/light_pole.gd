@tool
extends JunkProp
# Yard light pole, tall and thin so the sun draws a long shadow line.
# Arm points along +X, rotate the node to aim it.

@export_range(2.0, 10.0) var height := 6.2:
	set(v):
		height = v
		_changed()
@export var lamp_on := true:
	set(v):
		lamp_on = v
		_changed()


func footprint() -> float:
	return 0.3


func _build(kit: MeshKit, shapes: Array, rng: RandomNumberGenerator, th: JunkTheme) -> void:
	var cols := art_palette(th, JunkTheme.vary(th.steel, rng), th.paint(rng))
	cols[PropArt.STEEL] = main_col(JunkTheme.vary(th.steel, rng))
	cols[PropArt.CONCRETE] = th.concrete.darkened(0.15)
	kit.ao_h = 1.2
	kit.auto_outline = false   # Tall but thin: keep the base outline width.
	kit.outline_mult = outline_scale * 0.8

	# Base, stretched shaft, head on top.
	art(kit, "light_pole", "base", Transform3D(), cols)
	var shaft := Transform3D(Basis.from_scale(Vector3(1, height, 1)), Vector3(0, 0.3, 0))
	art(kit, "light_pole", "shaft", shaft, cols)
	art(kit, "light_pole", "head", Transform3D(Basis(), Vector3(0, 0.3 + height, 0)), cols)
	shapes.append(cyl_shape(0.34, 2.5, Vector3(0, 1.25, 0)))


# Lamp glass, own material so it can glow.
func _extra_meshes(parent: Node3D, rng: RandomNumberGenerator, th: JunkTheme) -> void:
	var kit := MeshKit.new(rng, th)
	kit.face_jitter = 0.0
	kit.ao_h = 0.0
	var cols := PropArt.palette(th, th.lamp, th.lamp)
	cols[PropArt.SHEEN] = th.lamp if lamp_on else th.glass_dark
	PropArt.add(kit, "light_pole", "glass", Transform3D(Basis(), Vector3(0, 0.3 + height, 0)), cols, 0.0, th)

	var mi := MeshInstance3D.new()
	mi.name = "Lamp"
	mi.mesh = kit.commit()
	mi.material_override = Looks.lamp() if lamp_on else Looks.solid()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
