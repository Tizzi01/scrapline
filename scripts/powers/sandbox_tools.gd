class_name SandboxTools
extends Node
# test keys for the powers sandbox: E spawns 4 walkers around hinge, R resets every cooldown,
# C toggles free cooldowns, X kills every robot, M toggles slow motion, P hides the HUD,
# G fills the overdrive meter

@export var spawn_count: int = 4
@export var ring_radius: float = 4.5
@export var max_walkers: int = 16   # stop spawning past this so the yard stays playable
@export var slow_scale: float = 0.25   # game speed while M slow motion is on

var slow := false
var _hint_built := false
var _hint: Label = null


func _process(_d: float) -> void:
	# slow motion goes through Juice (the only owner of time_scale); asking every frame keeps it on
	if slow:
		var juice := Power.scene_of(self).get_node_or_null("Slash/Juice") as Juice
		if juice != null:
			juice.slowmo(slow_scale, 0.2)
	if _hint_built:
		return
	var scene := Power.scene_of(self)
	if scene == null or scene.get("boot_done") != true:
		return
	var hud := scene.get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return
	_hint_built = true
	# the hint is a list of keyboard keys: no use on a phone (the ? button and POWERS panel are)
	if not OS.has_feature("mobile"):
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
		KEY_C:
			toggle_free_cooldowns()
			get_viewport().set_input_as_handled()
		KEY_X:
			clear_yard()
			get_viewport().set_input_as_handled()
		KEY_M:
			toggle_slow()
			get_viewport().set_input_as_handled()
		KEY_P:
			toggle_photo()
			get_viewport().set_input_as_handled()
		KEY_G:
			fill_overdrive()
			get_viewport().set_input_as_handled()


# G: fill the overdrive meter at once, to test overdrive without earning 8 kills first
func fill_overdrive() -> void:
	var od := get_parent().get_node_or_null("Overdrive") as Overdrive
	if od != null:
		od.add_charge(float(od.kills_to_fill))


# P: hide every button, number and panel (the HUD's Controls and Combat layers) for clean footage;
# the Fx layer (vignette) stays, it is part of the look
var photo := false


func toggle_photo() -> void:
	photo = not photo
	var hud := Power.scene_of(self).get_node_or_null("HUD")
	if hud == null:
		return
	for layer_name in ["Controls", "Combat"]:
		var layer := hud.get_node_or_null(layer_name) as CanvasLayer
		if layer != null:
			layer.visible = not photo


# M: quarter speed to study the effects; off again, the slowmo just runs out in 0.2 s
func toggle_slow() -> void:
	slow = not slow
	if _hint != null:
		_hint.text = _hint_text()


# kill every robot so a test starts from an empty yard
func clear_yard() -> void:
	var spawner := Power.scene_of(self).get_node_or_null("Dummies") as DummySpawner
	if spawner == null:
		return
	for e in spawner.all():
		e.apply_cut(["torso"], Vector3.UP, 0.6)


func toggle_free_cooldowns() -> void:
	Power.free_cooldowns = not Power.free_cooldowns
	if Power.free_cooldowns:
		reset_cooldowns()
	if _hint != null:
		_hint.text = _hint_text()


func _hint_text() -> String:
	var free := "ON" if Power.free_cooldowns else "off"
	var slo := "ON" if slow else "off"
	return "E spawn 4   X clear   R reset   C free cooldowns %s   M slow %s   P hide HUD   G fill overdrive   Q overdrive   T rush   H help" % [free, slo]


func _exit_tree() -> void:
	Power.free_cooldowns = false   # static, so it would otherwise survive a scene reload


func spawn_ring() -> void:
	var scene := Power.scene_of(self)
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
	_hint = lbl
	lbl.name = "SandboxHint"
	lbl.text = _hint_text()
	# top-left, right of the "?" help button; top-right belongs to the CAMERA and SLASH toggles
	lbl.offset_left = 84.0
	lbl.offset_top = 178.0
	lbl.offset_right = 760.0
	lbl.offset_bottom = 226.0   # room for two lines, the key list wraps
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85, 0.75))
	lbl.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(lbl)
