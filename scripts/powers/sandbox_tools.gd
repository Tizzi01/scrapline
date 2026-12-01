class_name SandboxTools
extends Node
# sandbox test keys

@export var spawn_count: int = 4
@export var ring_radius: float = 4.5
@export var max_walkers: int = 16
@export var slow_scale: float = 0.25

var slow := false
var god := false   # I key
var hold := false   # F key
var _held: Dictionary = {}   # was it walking before
var _hint_built := false
var _hint: Label = null


func _process(_d: float) -> void:
	# HingeHealth counts invuln down every frame
	if god:
		var health := Power.scene_of(self).get_node_or_null("Player/HingeHealth") as HingeHealth
		if health != null:
			health.invuln = maxf(health.invuln, 0.5)
	if hold:
		_hold_robots()
	# juice owns time_scale, slowmo runs out so ask every frame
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
		KEY_I:
			toggle_god()
			get_viewport().set_input_as_handled()
		KEY_F:
			toggle_hold()
			get_viewport().set_input_as_handled()


func toggle_hold() -> void:
	hold = not hold
	if hold:
		_hold_robots()
	else:
		_release_robots()
	if _hint != null:
		_hint.text = _hint_text()


func _hold_robots() -> void:
	for old in _held.keys():
		if not is_instance_valid(old):
			_held.erase(old)
	for e in get_tree().get_nodes_in_group("enemy"):
		var d := e as CyborgDummy
		if d == null:
			continue
		if not _held.has(d):
			_held[d] = d.walking
			_add_hold_tag(d)
		d.walking = false
		# AttackDirector adds the brain late, check every time
		for c in d.get_children():
			if c is RobotAttack:
				(c as Node).process_mode = Node.PROCESS_MODE_DISABLED


func _release_robots() -> void:
	for d in _held:
		if not is_instance_valid(d):
			continue
		(d as CyborgDummy).walking = _held[d]
		for c in (d as Node).get_children():
			if c is RobotAttack:
				(c as Node).process_mode = Node.PROCESS_MODE_INHERIT
		var tag := (d as Node).get_node_or_null("HoldTag")
		if tag != null:
			tag.queue_free()
	_held.clear()


func _add_hold_tag(d: CyborgDummy) -> void:
	var tag := Label3D.new()
	tag.name = "HoldTag"
	tag.text = "II"
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true   # readable through the head
	tag.font_size = 48
	tag.outline_size = 10
	tag.modulate = Color(0.55, 0.8, 1.0)
	tag.outline_modulate = Color(0.05, 0.08, 0.15)
	tag.position = Vector3(0, 2.0, 0)   # head is at about 1.4 m
	d.add_child(tag)
	d.destroyed.connect(tag.queue_free)


func toggle_god() -> void:
	god = not god
	if _hint != null:
		_hint.text = _hint_text()


func fill_overdrive() -> void:
	var od := get_parent().get_node_or_null("Overdrive") as Overdrive
	if od != null:
		od.add_charge(float(od.kills_to_fill))


# Fx layer stays, its part of the look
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


func toggle_slow() -> void:
	slow = not slow
	if _hint != null:
		_hint.text = _hint_text()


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
	var gd := "ON" if god else "off"
	var hd := "ON" if hold else "off"
	return "E spawn 4   X clear   R reset   C free cooldowns %s   M slow %s   I no damage %s   F hold robots %s   P hide HUD   G fill overdrive   Q overdrive   T rush   K combo challenge   H help" % [free, slo, gd, hd]


func _exit_tree() -> void:
	Power.free_cooldowns = false   # static, survives a scene reload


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
		# spawn_walker shifts 4 m toward -z, undo it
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
	# right of the ? button
	lbl.offset_left = 84.0
	lbl.offset_top = 178.0
	lbl.offset_right = 760.0
	lbl.offset_bottom = 226.0   # two lines
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85, 0.75))
	lbl.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(lbl)
