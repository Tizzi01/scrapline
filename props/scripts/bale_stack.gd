@tool
class_name BaleStack
extends JunkProp
# Crushed-car cubes (bales), stacked, squashed layers of faded paint and rust.

@export_range(1, 4) var count := 2:
	set(v):
		count = v
		_changed()
@export_range(0.8, 2.0) var size := 1.35:
	set(v):
		size = v
		_changed()


func footprint() -> float:
	return size * 0.8


func _build(kit: MeshKit, shapes: Array, rng: RandomNumberGenerator, th: JunkTheme) -> void:
	kit.ao_h = 1.0

	# Each cube a little off and turned, bottom one centred.
	for i in count:
		var y := i * size * 0.97
		var yaw := rng.randf_range(-10.0, 10.0) + (rng.randi() % 4) * 90.0
		var off := (
			Vector3(rng.randf_range(-0.08, 0.08), y, rng.randf_range(-0.08, 0.08)) if i > 0
			else Vector3.ZERO
		)
		bale_parts(kit, Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), off), size, rng, th, rust, tint)

	var h := count * size * 0.97
	shapes.append(box_shape(Vector3(size * 1.08, h, size * 1.08), Vector3(0, h * 0.5, 0)))


# One crushed-car cube (modelled 1 m, scaled to s), layer colours from the theme paints.
static func bale_parts(
	kit: MeshKit, base: Transform3D, s: float, rng: RandomNumberGenerator,
	th: JunkTheme, rust_amt: float, tint_col := Color.WHITE
) -> void:
	var c1 := JunkTheme.vary(th.paint(rng), rng, 0.1)
	var main := Color(c1.r * tint_col.r, c1.g * tint_col.g, c1.b * tint_col.b)
	var cols := PropArt.palette(th, main, JunkTheme.vary(th.paint(rng), rng, 0.1))
	var part := "bale" if rng.randf() < 0.5 else "bale_b"
	var xf := base * Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3.ZERO)
	PropArt.add(kit, "bale", part, xf, cols, rust_amt, th)
