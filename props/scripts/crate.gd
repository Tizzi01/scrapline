@tool
extends JunkProp
# Wooden crate or a small stack, solid box per crate (never walk onto it).

@export_range(0.4, 2.0) var size := 1.0:
	set(v):
		size = v
		_changed()
@export_range(1, 3) var stack := 1:
	set(v):
		stack = v
		_changed()


func footprint() -> float:
	return size * 0.8


func _build(kit: MeshKit, shapes: Array, rng: RandomNumberGenerator, th: JunkTheme) -> void:
	kit.use_low = rust > 0.0
	kit.low_col = th.rust_dark.lerp(th.wood_dark, 0.5)
	kit.low_h = 0.5 * rust
	var wood := JunkTheme.vary(th.wood, rng)
	var cols := art_palette(th, wood, JunkTheme.vary(th.paint(rng), rng))
	cols[PropArt.MAIN_DARK] = JunkTheme.vary(th.wood_dark, rng)
	var sc := Basis.from_scale(Vector3.ONE * size)
	var y := 0.0

	if stack >= 2:
		# The modelled stack: a crate and a smaller one turned on top (1 m model, scaled).
		art(kit, "crate", "crate_stack", Transform3D(sc, Vector3.ZERO), cols)
		shapes.append(box_shape(Vector3(size, size, size), Vector3(0, size * 0.5, 0)))
		var s2 := size * 0.86
		var top := Vector3(0.05, 1.0, -0.04) * size + Vector3(0, s2 * 0.5, 0)
		shapes.append(box_shape(Vector3(s2, s2, s2), top, 14.0))
		y = size + s2
	else:
		art(kit, "crate", "crate", Transform3D(sc, Vector3.ZERO), cols)
		shapes.append(box_shape(Vector3(size, size, size), Vector3(0, size * 0.5, 0)))
		y = size

	# Third crate on top, smaller and twisted.
	if stack >= 3:
		var s3 := size * rng.randf_range(0.66, 0.74)
		var off := Vector3(rng.randf_range(-0.06, 0.06), y, rng.randf_range(-0.06, 0.06))
		var yaw := rng.randf_range(-20.0, 20.0)
		var b := Basis(Vector3.UP, deg_to_rad(yaw)).scaled(Vector3.ONE * s3)
		art(kit, "crate", "crate", Transform3D(b, off), cols)
		shapes.append(box_shape(Vector3(s3, s3, s3), off + Vector3(0, s3 * 0.5, 0), yaw))
