class_name ScoreKeeper
extends Node

signal scored(points: int, at: Vector3, perfect: bool)

@export_range(10, 1000, 10) var points_per_kill := 100
@export_range(0.5, 5.0, 0.1) var combo_window := 2.0
@export_range(1, 10, 1) var max_combo := 5
@export_range(1, 5, 1) var perfect_bonus := 2             # mid wind-up kill = x this

var score := 0
var combo := 0
var combo_left := 0.0
var score_label: Label
var combo_label: Label


func _ready() -> void:
	# tests load main inside their own scene
	if get_tree().current_scene != get_parent():
		set_process(false)
		return

	score_label = get_tree().current_scene.get_node_or_null("HUD/Combat/Score") as Label
	combo_label = get_tree().current_scene.get_node_or_null("HUD/Combat/Combo") as Label

	var spawner := get_node("../Dummies") as DummySpawner
	spawner.spawned.connect(_watch)
	for r in get_tree().get_nodes_in_group("enemy"):
		_watch(r)

	var hh := get_node("../Player").get_node_or_null("HingeHealth") as HingeHealth
	if hh != null:
		hh.died.connect(_reset)
	_refresh()


func _watch(r: Node) -> void:
	if r is CyborgDummy and not r.has_meta("scored"):
		r.set_meta("scored", true)
		r.destroyed.connect(_on_kill.bind(r))


func _process(delta: float) -> void:
	if combo_left > 0.0:
		combo_left -= delta
		if combo_left <= 0.0:
			combo = 0
			_refresh()


func _on_kill(r: Node3D) -> void:
	combo = mini(combo + 1, max_combo)
	combo_left = combo_window

	var brain := r.get_node_or_null("RobotAttack") as RobotAttack
	var perfect := brain != null and brain.state in [RobotAttack.State.WINDUP, RobotAttack.State.SWING]

	var pts := points_per_kill * combo * (perfect_bonus if perfect else 1)
	score += pts
	scored.emit(pts, r.global_position, perfect)

	if perfect:
		var juice := get_tree().current_scene.get_node_or_null("Slash/Juice") as Juice
		if juice != null:
			juice.slowmo(0.35, 0.25)

	_refresh()
	_pop(score_label)


func _reset() -> void:
	score = 0
	combo = 0
	combo_left = 0.0
	_refresh()


func _refresh() -> void:
	if score_label != null:
		score_label.text = str(score)
	if combo_label != null:
		combo_label.text = "x%d COMBO" % combo if combo > 1 else ""


func _pop(l: Label) -> void:
	if l == null:
		return
	l.pivot_offset = l.size / 2.0
	var tw := create_tween()
	tw.tween_property(l, "scale", Vector2(1.3, 1.3), 0.06)
	tw.tween_property(l, "scale", Vector2.ONE, 0.15)
