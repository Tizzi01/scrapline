@tool
extends JunkProp
## A stack of tyres. A single tyre (count 1) can be pushable.

@export_range(1, 7) var count := 3:
	set(v):
		count = v
		_changed()
@export_range(0.3, 0.7) var radius := 0.45:
	set(v):
		radius = v
		_changed()


func can_push() -> bool:
	return count == 1


func casts_shadow() -> bool:
	return count > 1  # A single lying tyre is 25 cm tall: the ground stain grounds it.


func push_mass() -> float:
	return 9.0


func footprint() -> float:
	return radius * 1.1


func _build(kit: MeshKit, shapes: Array, rng: RandomNumberGenerator, th: JunkTheme) -> void:
	kit.ao_h = 0.7
	var cols := art_palette(th, th.rubber, th.paint(rng))
	cols[PropArt.RUBBER] = main_col(JunkTheme.vary(th.rubber, rng, 0.15))
	var step := radius * 0.54 * 0.97   # Model: 1 m radius, 0.54 m tall.
	var sc := Vector3.ONE * radius
	var n := count
	var y := 0.0
	if count >= 4:
		# The modelled slumped stack of four.
		art(kit, "tyre", "tyre_stack", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(sc), Vector3.ZERO), cols)
		n = count - 4
		y = 4.0 * step
	for i in n:
		var off := Vector3(rng.randf_range(-0.05, 0.05), y + i * step, rng.randf_range(-0.05, 0.05))
		var b := Basis.from_euler(Vector3(deg_to_rad(rng.randf_range(-2.5, 2.5)), rng.randf_range(0.0, TAU), deg_to_rad(rng.randf_range(-2.5, 2.5))))
		var part := "tyre_worn" if (i + count) % 2 == 1 else "tyre"
		art(kit, "tyre", part, Transform3D(b.scaled(sc), off), cols)
	var h := count * step + radius * 0.06
	shapes.append(cyl_shape(radius + 0.03, h, Vector3(0, h * 0.5, 0)))
