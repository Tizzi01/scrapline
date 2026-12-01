class_name SandboxTools
extends Node
# test keys for the powers sandbox: E spawns 4 walkers around hinge, R resets every cooldown

@export var spawn_count: int = 4
@export var ring_radius: float = 4.5
@export var max_walkers: int = 16   # stop spawning past this so the yard stays playable

var _hint_built := false


func _process(_d: float) -> void:
	if _hint_built:
		return
	var scene := get_tree().current_scene
	if scene == null or scene.get("boot_done") != true:
		return
	var hud := scene.get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return
	_hint_built = true
	_build_hint(layer)


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey):
		return
	var k := ev as InputEventKey
	if not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_E:
			spawn_ring()
			get_viewport().set_input_as_handled()
		KEY_R:
			reset_cooldowns()
			get_viewport().set_input_as_handled()


func spawn_ring() -> void:
	var scene := get_tree().current_scene
	var spawner := scene.get_node_or_null("Dummies") as DummySpawner
	var player := scene.get_node_or_null("Player") as Node3D
	if spawner == null or player == null:
		return
	var room := max_walkers - spawner.walkers.size()
	var n := mini(spawn_count, room)
	if n <= 0:
		return
	var start := randf() * TAU
	for i in n:
		var a := start + TAU * float(i) / float(n)
		var at := player.global_position + Vector3(sin(a), 0.0, cos(a)) * ring_radius
		# spawn_walker shifts 4 m toward -z and clamps to the yard, so undo the shift first
		spawner.spawn_walker(at + Vector3(0, 0, 4.0))


func reset_cooldowns() -> void:
	for c in get_parent().get_children():
		if c is Power:
			(c as Power).reset_cooldown()


func _build_hint(layer: CanvasLayer) -> void:
	var lbl := Label.new()
	lbl.name = "SandboxHint"
	lbl.text = "E spawn 4   R reset cooldowns   Q overdrive"
	lbl.anchor_left = 1.0
	lbl.anchor_top = 0.0
	lbl.anchor_right = 1.0
	lbl.anchor_bottom = 0.0
	lbl.offset_left = -420.0
	lbl.offset_top = 10.0
	lbl.offset_right = -12.0
	lbl.offset_bottom = 34.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85, 0.75))
	lbl.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(lbl)
