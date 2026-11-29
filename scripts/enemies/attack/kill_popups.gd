class_name KillPopups
extends Node3D
# Floating "+100" over every robot you take apart, gold PERFECT for timed cuts.
# This node sits in main.tscn, listens to the ScoreKeeper.

@export var score_path: NodePath = ^"../ScoreKeeper"
@export_range(0.3, 3.0, 0.1) var float_time := 0.9      ## How long the number hangs around (s).
@export_range(0.2, 3.0, 0.1) var rise := 1.2             ## How high it floats up (m).
@export var normal_color := Color(1.0, 0.95, 0.85)
@export var perfect_color := Color(1.0, 0.8, 0.2)


func _ready() -> void:
	var sk := get_node_or_null(score_path) as ScoreKeeper
	if sk != null:
		sk.scored.connect(_pop)


func _pop(points: int, at: Vector3, perfect: bool) -> void:
	var l := Label3D.new()
	l.text = ("PERFECT +%d" if perfect else "+%d") % points
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 72 if perfect else 56
	l.outline_size = 18
	l.modulate = perfect_color if perfect else normal_color
	l.outline_modulate = Color(0.1, 0.07, 0.05)
	l.pixel_size = 0.006
	add_child(l)
	l.global_position = at + Vector3(0, 1.6, 0)

	# Float up and fade, then clean up.
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "global_position", l.global_position + Vector3(0, rise, 0), float_time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, float_time).set_delay(float_time * 0.4)
	tw.chain().tween_callback(l.queue_free)
