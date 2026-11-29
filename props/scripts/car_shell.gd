@tool
extends JunkProp
# Crushed car shell (sedan, pickup or a sedan on its roof), rust rising from the ground.
# Front is -Z, collision is one box around the model.

@export var paint := Color(0, 0, 0, 0): ## Alpha 0 = a faded paint from the theme.
	set(v):
		paint = v
		_changed()
@export var flipped := false: ## Lying on its roof.
	set(v):
		flipped = v
		_changed()
@export_range(0.0, 0.25) var crush := 0.08:
	set(v):
		crush = v
		_changed()


@export_range(0, 2) var model := 0: ## 0 = from position, 1 = sedan, 2 = pickup (not when flipped).
	set(v):
		model = v
		_changed()


func footprint() -> float:
	return 1.9


func _build(kit: MeshKit, shapes: Array, rng: RandomNumberGenerator, th: JunkTheme) -> void:
	var col := paint if paint.a > 0.0 else th.paint(rng)
	var p2 := th.paint(rng)
	var cols := art_palette(th, JunkTheme.vary(col, rng), JunkTheme.vary(p2, rng))
	kit.use_low = rust > 0.0 and not flipped
	kit.low_col = th.rust.lerp(th.rust_dark, 0.4)
	kit.low_h = 0.25 + 0.6 * rust

	# Pick the model.
	var part := "car_flipped"
	if not flipped:
		var m := model if model > 0 else 1 + (rng.randi() % 2)
		part = "car_a" if m == 1 else "car_b"

	# Crush squashes the shell a part more (0.08 = as modelled).
	var squash := clampf(1.0 - (crush - 0.08) * 0.8, 0.8, 1.06)
	var xf := Transform3D(Basis.from_scale(Vector3(1.0, squash, 1.0)), Vector3.ZERO)
	art(kit, "car_shell", part, xf, cols)

	# Collision box, capped at 1.5 m tall.
	var box := PropArt.aabb_of("car_shell", part, xf)
	box.size.y = minf(box.size.y, 1.5)
	shapes.append(aabb_shape(box, 0.06))
