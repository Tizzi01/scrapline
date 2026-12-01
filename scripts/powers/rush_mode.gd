class_name RushMode
extends Node
# T starts a 30 second rush: robots keep spawning around hinge, count how many you take down

@export var length: float = 30.0
@export var spawn_every: float = 2.0
@export var per_spawn: int = 2
@export var keep_best := true   # save the best score between sessions (tests turn this off)

const SAVE_PATH := "user://powers_sandbox.cfg"

var best := 0
var _running := false
var _left := 0.0
var _spawn_t := 0.0
var _kills := 0
var _hooked := false
var _label: Label = null
var _fade: Tween = null


func _ready() -> void:
	if not keep_best:
		return
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best = int(cfg.get_value("rush", "best", 0))


func _save_best() -> void:
	if not keep_best:
		return
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)   # keep anything else in the file
	cfg.set_value("rush", "best", best)
	cfg.save(SAVE_PATH)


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
	_wave = 0
	_kills_at_start = _power_kills()
	_show("RUSH  %d" % ceili(_left))


# kills per power so far (KillTracker), to find this round's best power at the end
var _kills_at_start: Dictionary = {}


func _power_kills() -> Dictionary:
	var out := {}
	var tracker := get_parent().get_node_or_null("KillTracker") as KillTracker
	if tracker == null:
		return out
	for c in get_parent().get_children():
		if c is Power:
			out[c] = tracker.kills_of(c as Power)
	return out


# "   top power SLAM (9)", or "" when no power got a kill this round
func _top_power_text() -> String:
	var now := _power_kills()
	var top: Power = null
	var top_n := 0
	for p in now:
		var n: int = int(now[p]) - int(_kills_at_start.get(p, 0))
		if n > top_n:
			top_n = n
			top = p
	return "" if top == null else "   top power %s (%d)" % [top.label, top_n]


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


# waves take turns between three shapes so different powers shine:
# a line (warp, bolt), a tight cluster (slam, nuke), a ring around you (void, shield)
var _wave := 0


func _spawn_wave() -> void:
	var scene := Power.scene_of(self)
	var spawner := scene.get_node_or_null("Dummies") as DummySpawner
	var player := scene.get_node_or_null("Player") as Node3D
	if spawner == null or player == null:
		return
	var center := player.global_position
	var spots: Array[Vector3] = []
	var a := randf() * TAU
	var out := Vector3(sin(a), 0.0, cos(a))
	match _wave % 3:
		0:   # line heading away from hinge
			for i in per_spawn + 1:
				spots.append(center + out * (4.0 + 2.0 * i))
		1:   # tight cluster a few metres out
			var hub := center + out * 5.0
			for i in per_spawn + 1:
				spots.append(hub + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)))
		2:   # ring around hinge
			var n := per_spawn + 2
			for i in n:
				var b := a + TAU * float(i) / float(n)
				spots.append(center + Vector3(sin(b), 0.0, cos(b)) * 5.0)
	_wave += 1

	# same robot cap as the sandbox E key (MAX ROBOTS in the POWERS panel)
	var tools := get_parent().get_node_or_null("SandboxTools") as SandboxTools
	var cap := tools.max_walkers if tools != null else 16
	for at in spots:
		if spawner.walkers.size() >= cap:
			return
		# spawn_walker shifts 4 m toward -z and clamps to the yard, so undo the shift first
		spawner.spawn_walker(at + Vector3(0, 0, 4.0))


func _finish() -> void:
	_running = false
	var record := _kills > best
	best = maxi(best, _kills)
	if record:
		_save_best()
	_show("RUSH OVER   %d kills%s%s" % [_kills, "   NEW BEST" if record else "   best %d" % best, _top_power_text()])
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
	Power.watch_kills(spawner, _on_kill)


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
