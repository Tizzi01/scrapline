class_name HingeDodge
extends Node
# Quick dash to slip past a robot's swing, space on pc, DODGE button on the phone.
# This node sits in main.tscn, knobs right here in the inspector.

@export var player_path: NodePath = ^"../Player"
@export_range(0.5, 5.0, 0.1) var distance := 2.4       ## How far the dodge goes (m).
@export_range(0.05, 0.6, 0.01) var time := 0.18        ## How long the dash takes (s).
@export_range(0.0, 1.0, 0.05) var safe_time := 0.35    ## Cannot get hit for this long (s).
@export_range(0.0, 3.0, 0.05) var cooldown := 0.7      ## Rest before the next dodge (s).

var player: Player
var health: HingeHealth
var button: BaseButton
var cool := 0.0
var left := 0.0


func _ready() -> void:
	player = get_node(player_path) as Player
	health = player.get_node_or_null("HingeHealth") as HingeHealth

	# Space bar on pc.
	if not InputMap.has_action("dodge"):
		InputMap.add_action("dodge")
		var e := InputEventKey.new()
		e.physical_keycode = KEY_SPACE
		InputMap.action_add_event("dodge", e)

	# The on screen button lives in the hud.
	button = get_tree().current_scene.get_node_or_null("HUD/Combat/DodgeButton") as BaseButton
	if button != null:
		button.pressed.connect(dodge)


