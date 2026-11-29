class_name WaveDirector
extends Node
# Sends robots at Hinge in waves, each wave has one more robot.
# This node sits in main.tscn, knobs are right here in the inspector.

@export var enabled := true
@export var player_path: NodePath = ^"../Player"
@export var spawner_path: NodePath = ^"../Dummies"

@export_range(0.0, 10.0, 0.5) var first_delay := 3.0      ## Seconds before wave 1.
@export_range(0.0, 10.0, 0.5) var between_waves := 2.5    ## Rest after a wave is cleared.
@export_range(1, 10, 1) var first_count := 2               ## Robots in wave 1.
@export_range(0, 5, 1) var extra_per_wave := 1             ## How many more each wave.
@export_range(1, 12, 1) var max_count := 8                 ## Cap so it never gets silly.
@export_range(3.0, 12.0, 0.5) var spawn_distance := 6.5    ## How far from Hinge they pop in (m).

var player: Player
var spawner: DummySpawner
var wave := 0
var timer := 0.0
var waiting := true
var banner: Label


func _ready() -> void:
	# Only in the real game, tests load main inside their own scene.
	if not enabled or get_tree().current_scene != get_parent():
		set_process(false)
		return

	player = get_node(player_path) as Player
	spawner = get_node(spawner_path) as DummySpawner
	timer = first_delay
	_build_banner()

	# When Hinge goes down, waves start over.
	var hh := player.get_node_or_null("HingeHealth") as HingeHealth
	if hh != null:
		hh.died.connect(_on_died)


func _process(delta: float) -> void:
	# Wave still going, wait till every walker is gone.
	if not waiting:
		if spawner.walkers.is_empty():
			waiting = true
			timer = between_waves
			_show("WAVE %d CLEARED" % wave)
		return

	timer -= delta
	if timer <= 0.0:
		waiting = false
		_next_wave()


func _next_wave() -> void:
	wave += 1
	var count := mini(first_count + extra_per_wave * (wave - 1), max_count)
	_show("WAVE %d" % wave)

	# Spread them in a ring around Hinge so they come from all sides.
	var start := randf() * TAU
	for i in count:
		var a := start + TAU * float(i) / float(count)
		var at := player.global_position + Vector3(sin(a), 0.0, cos(a)) * spawn_distance
		spawner.spawn_walker(at + Vector3(0, 0, 4.0))   # Spawn_walker shifts it 4 m up, undo that.


# Big text in the middle that fades out: uses HUD/Combat/WaveBanner if its there.
func _build_banner() -> void:
	var in_hud := get_tree().current_scene.get_node_or_null("HUD/Combat/WaveBanner") as Label
	if in_hud != null:
		banner = in_hud
		banner.modulate.a = 0.0
		return

	var layer := CanvasLayer.new()
	add_child(layer)

	banner = Label.new()
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.position = Vector2(-200, 140)
	banner.size = Vector2(400, 60)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 40)
	banner.add_theme_color_override("font_color", Color(1.0, 0.93, 0.8))
	banner.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	banner.add_theme_constant_override("outline_size", 10)
	banner.modulate.a = 0.0
	layer.add_child(banner)


func _show(text: String) -> void:
	banner.text = text
	banner.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_property(banner, "modulate:a", 0.0, 0.5)


# Hinge went down: say what wave he got to, clear the robots, start over.
func _on_died() -> void:
	_show("DOWN ON WAVE %d" % wave)
	for w in spawner.walkers.duplicate():
		if is_instance_valid(w):
			w.queue_free()
	spawner.walkers.clear()

	wave = 0
	waiting = true
	timer = first_delay + 2.0
