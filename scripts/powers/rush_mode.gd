class_name RushMode
extends Node
# T starts a 30 second rush: robots keep spawning around hinge, count how many you take down

@export var length: float = 30.0
@export var spawn_every: float = 2.0
@export var per_spawn: int = 2

var best := 0
var _running := false
var _left := 0.0
var _spawn_t := 0.0
var _kills := 0
var _hooked := false
var _label: Label = null
var _fade: Tween = null


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey):
		return
	var k := ev as InputEventKey
	if k.pressed and not k.echo and k.keycode == KEY_T and not _running:
		start()
		get_viewport().set_input_as_handled()


func start() -> void:
	_hook_spawner()
	if _fade != null and _fade.is_valid():
		_fade.kill()   # last round's "RUSH OVER" fade would hide the new countdown
	_running = true
	_left = length
	_spawn_t = 0.0
	_kills = 0
	_show("RUSH  %d" % ceili(_left))


func _process(delta: float) -> void:
	if not _running:
		return
	_left -= delta
	_spawn_t -= delta
	if _spawn_t <= 0.0:
		_spawn_t = spawn_every
		_spawn_wave()
	if _left <= 0.0:
		_finish()
		return
	_show("RUSH  %d     kills %d" % [ceili(_left), _kills])


func _spawn_wave() -> void:
	var scene := Power.scene_of(self)
	var spawner := scene.get_node_or_null("Dummies") as DummySpawner
	var player := scene.get_node_or_null("Player") as Node3D
	if spawner == null or player == null:
		return
	for i in per_spawn:
		if spawner.walkers.size() >= 16:
			return
		var a := randf() * TAU
		var at := player.global_position + Vector3(sin(a), 0.0, cos(a)) * randf_range(4.0, 7.0)
		# spawn_walker shifts 4 m toward -z and clamps to the yard, so undo the shift first
		spawner.spawn_walker(at + Vector3(0, 0, 4.0))


func _finish() -> void:
	_running = false
	var record := _kills > best
	best = maxi(best, _kills)
	_show("RUSH OVER   %d kills%s" % [_kills, "   NEW BEST" if record else "   best %d" % best])
	_fade = _label.create_tween()
	_fade.tween_interval(3.0)
	_fade.tween_property(_label, "modulate:a", 0.0, 0.6)


func _hook_spawner() -> void:
	if _hooked:
		return
	var spawner := Power.scene_of(self).get_node_or_null("Dummies") as DummySpawner
	if spawner == null:
		return
	_hooked = true
	for c in spawner.get_children():
		_hook(c)
	spawner.child_entered_tree.connect(_hook)


func _hook(n: Node) -> void:
	if n is CyborgDummy and not n.destroyed.is_connected(_on_kill):
		n.destroyed.connect(_on_kill)


func _on_kill() -> void:
	if _running:
		_kills += 1


func _show(text: String) -> void:
	if _label == null or not is_instance_valid(_label):
		var layer := Power.scene_of(self).get_node_or_null("HUD/Controls") as CanvasLayer
		if layer == null:
			return
		_label = Label.new()
		_label.name = "RushLabel"
		_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_label.offset_left = -300.0
		_label.offset_right = 300.0
		_label.offset_top = 330.0   # under the wave banner and the level and orb popups
		_label.offset_bottom = 380.0
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.add_theme_font_size_override("font_size", 34)
		_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
		_label.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
		_label.add_theme_constant_override("outline_size", 9)
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_label)
	_label.text = text
	_label.modulate.a = 1.0
