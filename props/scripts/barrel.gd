@tool
extends JunkProp
# Oil drum, upright ones can be pushable (stays upright), tipped ones are static.

@export var tipped := false:
	set(v):
		tipped = v
		_changed()
@export var paint := Color(0, 0, 0, 0): ## Alpha 0 = pick from the theme.
	set(v):
		paint = v
		_changed()


func can_push() -> bool:
	return not tipped


func push_mass() -> float:
	return 18.0


func footprint() -> float:
	return 0.55


func _build(kit: MeshKit, shapes: Array, rng: RandomNumberGenerator, th: JunkTheme) -> void:
	# Colour: 2 in 4 paint, else rust or oily steel.
	var base_col := paint
	if base_col.a <= 0.0:
		var pick := rng.randi() % 4
		base_col = th.paint(rng) if pick < 2 else (th.rust if pick == 2 else th.oil.lerp(th.steel_dark, 0.5))
	var cols := art_palette(th, JunkTheme.vary(base_col, rng), th.paint(rng))

	# Rust rising from the ground, upright only.
	kit.use_low = rust > 0.0 and not tipped
	kit.low_col = th.rust_dark
	kit.low_h = 0.7 * rust

	var yaw := Basis(Vector3.UP, rng.randf_range(0.0, TAU))
	if tipped:
		art(kit, "oil_drum", "drum_tipped", Transform3D(), cols)
		shapes.append(box_shape(Vector3(1.0, 0.84, 0.84), Vector3(0, 0.42, 0)))
	else:
		art(kit, "oil_drum", "drum", Transform3D(yaw, Vector3.ZERO), cols)
		shapes.append(cyl_shape(0.43, 1.0, Vector3(0, 0.5, 0)))
