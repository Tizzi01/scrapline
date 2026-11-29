@tool
extends JunkProp
# A run of corrugated fence panels along local +X, centred on the node, yard side is local +Z.
# The wall's inner face sits exactly at local z = 0, optional gate is welded shut (still solid).

@export var length := 22.0:
	set(v):
		length = v
		_changed()
@export var height_min := 2.1:
	set(v):
		height_min = v
		_changed()
@export var height_max := 2.9:
	set(v):
		height_max = v
		_changed()
@export var panel_min := 1.8:
	set(v):
		panel_min = v
		_changed()
@export var panel_max := 2.7:
	set(v):
		panel_max = v
		_changed()
@export var gate_at := -999.0: ## Local x of the gate centre (-999 = no gate).
	set(v):
		gate_at = v
		_changed()
@export var gate_width := 3.2:
	set(v):
		gate_width = v
		_changed()


func footprint() -> float:
	return 0.0


func _build(kit: MeshKit, shapes: Array, rng: RandomNumberGenerator, th: JunkTheme) -> void:
	kit.ao_h = 1.4
	kit.use_low = rust > 0.0
	kit.low_col = th.rust_dark
	kit.low_h = 0.8 * rust
	var x := -length * 0.5
	var end := length * 0.5
	var has_gate := gate_at > -900.0
	var g0 := gate_at - gate_width * 0.5
	var g1 := gate_at + gate_width * 0.5

	# Walk along x, panel by panel, gate drops in where it sits.
	while x < end - 0.05:
		if has_gate and x >= g0 - 0.05 and x < g1:
			_gate(kit, g0, g1, rng, th)
			x = g1
			continue
		var w := rng.randf_range(panel_min, panel_max)
		var stop := end
		if has_gate and x < g0:
			stop = g0
		if x + w > stop - 0.6:
			w = stop - x  # Stretch to the end, no tiny last panel.
		_panel(kit, x, w, rng.randf_range(height_min, height_max), rng, th)
		x += w

	# One wall for the whole run.
	var hh := maxf(height_max, 1.0) + 1.0
	shapes.append(box_shape(Vector3(length + 0.4, hh, 0.3), Vector3(0, hh * 0.5, -0.15)))


func _panel(kit: MeshKit, x0: float, w: float, h: float, rng: RandomNumberGenerator, th: JunkTheme) -> void:
	# Colour: mostly rust shades, sometimes paint.
	var pick := rng.randf()
	var base := (
		th.rust if pick < 0.45
		else (th.rust_light if pick < 0.65 else (th.rust_dark if pick < 0.8 else th.paint(rng)))
	)
	var p2 := th.paint(rng) if rng.randf() < 0.6 else th.rust_light
	var cols := art_palette(th, JunkTheme.vary(base, rng, 0.1), JunkTheme.vary(p2, rng, 0.08))

	var lean := rng.randf_range(-3.5, 3.5)
	var v := rng.randf()
	var part := "fence_a" if v < 0.5 else ("fence_b" if v < 0.75 else "fence_c")

	# Panels are modelled 2.2 m wide, 2.5 m tall, from x = 0, sheet just behind z = 0.
	var b := Basis(Vector3.RIGHT, deg_to_rad(lean)) * Basis.from_scale(Vector3(w / 2.2, h / 2.5, 1.0))
	art(kit, "fence_panel", part, Transform3D(b, Vector3(x0, 0, 0)), cols)


func _gate(kit: MeshKit, g0: float, g1: float, rng: RandomNumberGenerator, th: JunkTheme) -> void:
	var h := clampf(height_max * 0.95, 1.4, 2.4)
	var steel := JunkTheme.vary(th.steel, rng)

	# Posts and rails.
	for x in [g0, (g0 + g1) * 0.5, g1]:
		kit.cyl(0.08, 0.08, h + 0.3, 6, MeshKit.xf(Vector3(x, (h + 0.3) * 0.5, -0.05)), th.steel_dark)
	for yy in [0.2, h * 0.55, h]:
		kit.box(Vector3(g1 - g0, 0.07, 0.07), MeshKit.xf(Vector3((g0 + g1) * 0.5, yy, -0.05)), steel)

	# Bars.
	var bars := int((g1 - g0) / 0.22)
	for i in bars:
		var x := g0 + (g1 - g0) * (i + 0.5) / bars
		var bar_at := MeshKit.xf(Vector3(x, h * 0.5 + 0.1, -0.05))
		kit.box(Vector3(0.03, h - 0.2, 0.03), bar_at, steel.darkened(0.1))

	# Diagonal braces.
	var half := (g1 - g0) * 0.5
	var ang := rad_to_deg(atan2(h - 0.2, half))
	kit.box(
		Vector3(sqrt(half * half + h * h), 0.06, 0.05),
		MeshKit.xf(Vector3(g0 + half * 0.5, h * 0.5 + 0.1, -0.03), Vector3(0, 0, ang)), steel
	)
	kit.box(
		Vector3(sqrt(half * half + h * h), 0.06, 0.05),
		MeshKit.xf(Vector3(g1 - half * 0.5, h * 0.5 + 0.1, -0.03), Vector3(0, 0, -ang)), steel
	)

	# Chain and lock in the middle.
	var lock_at := MeshKit.xf(Vector3((g0 + g1) * 0.5 + 0.12, h * 0.55, 0.02))
	kit.box(Vector3(0.16, 0.2, 0.08), lock_at, th.rust_dark)
