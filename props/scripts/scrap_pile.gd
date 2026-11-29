@tool
extends JunkProp
## A heap of scrap (3 modelled heaps: pipes, panels, a car door, wheel rims), scaled to `radius`.
## Collision is one cylinder around it, and the pieces stay inside it.

@export_range(0.6, 3.5) var radius := 1.6:
	set(v):
		radius = v
		_changed()
@export_range(0.3, 2.0) var height_scale := 1.0:
	set(v):
		height_scale = v
		_changed()
@export_range(0, 12) var pieces := 2: ## Loose parts (pipe, panel, wheel rim) around the foot.
	set(v):
		pieces = v
		_changed()


@export_range(0, 3) var model := 0: ## 0 = picked from the position, 1-3 = heap A (tall, pipes), B (flat, door), C (pointy).
	set(v):
		model = v
		_changed()


func footprint() -> float:
	return radius


func _build(kit: MeshKit, shapes: Array, rng: RandomNumberGenerator, th: JunkTheme) -> void:
	var h := radius * 0.62 * height_scale
	var cols := art_palette(th, JunkTheme.vary(th.paint(rng), rng), JunkTheme.vary(th.paint(rng), rng))
	kit.ao_h = 0.8
	var m := model if model > 0 else 1 + (rng.randi() % 3)
	var part: String = ["heap_a", "heap_b", "heap_c"][m - 1]
	var k := radius / 1.6   # The heaps are modelled for radius 1.6.
	var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis.from_scale(Vector3(k, k * height_scale, k))
	art(kit, "scrap_heap", part, Transform3D(b, Vector3.ZERO), cols)
	# Loose parts around the foot, kept inside the collision ring.
	var bits := ["bit_pipe", "bit_panel", "bit_rim"]
	for i in pieces:
		var a := rng.randf_range(0.0, TAU)
		var r := radius * rng.randf_range(0.62, 0.8)
		var bb := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * clampf(k, 0.6, 1.2))
		art(kit, "scrap_heap", bits[rng.randi() % bits.size()], Transform3D(bb, Vector3(cos(a) * r, 0.0, sin(a) * r)), cols)
	var ch := maxf(1.2, h + 0.4)
	shapes.append(cyl_shape(radius * 0.95, ch, Vector3(0, ch * 0.5, 0)))
