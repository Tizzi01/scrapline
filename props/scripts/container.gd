@tool
extends JunkProp
# Rusty shipping container, ribbed sides, doors on the +X end, rust streaks.

@export var length := 6.0:
	set(v):
		length = v
		_changed()
@export var width := 2.45:
	set(v):
		width = v
		_changed()
@export var height := 2.6:
	set(v):
		height = v
		_changed()
@export var paint := Color(0, 0, 0, 0): ## Alpha 0 = theme rust.
	set(v):
		paint = v
		_changed()


func footprint() -> float:
	return width * 0.9


func _build(kit: MeshKit, shapes: Array, rng: RandomNumberGenerator, th: JunkTheme) -> void:
	var col := JunkTheme.vary(paint if paint.a > 0.0 else th.rust, rng, 0.05)
	var cols := art_palette(th, col, th.paint(rng))
	kit.ao_h = 1.6
	kit.use_low = rust > 0.0
	kit.low_col = th.rust_dark
	kit.low_h = 0.9 * rust

	# The model is 6 x 2.6 x 2.45 m, other sizes stretch it.
	var sc := Vector3(length / 6.0, height / 2.6, width / 2.45)
	art(kit, "container", "container", Transform3D(Basis.from_scale(sc), Vector3.ZERO), cols)

	var box_size := Vector3(length + 0.12, height + 0.15, width + 0.12)
	shapes.append(box_shape(box_size, Vector3(0, (height + 0.15) * 0.5, 0)))
