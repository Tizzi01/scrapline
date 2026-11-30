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


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("dodge"):
		dodge()


func _physics_process(delta: float) -> void:
	cool = maxf(0.0, cool - delta)

	# End of the dash, hand control back.
	if left > 0.0:
		left -= delta
		if left <= 0.0:
			player.dash_to = Vector3.INF


func dodge() -> void:
	if cool > 0.0 or player.stunned or (health != null and not health.alive):
		return

	# Go where the stick points, or hop backwards if your standing still.
	var dir := Vector3(player.move_input.x, 0.0, player.move_input.y)
	if dir.length() < 0.1:
		dir = Vector3(sin(player.facing), 0.0, cos(player.facing))
	dir = dir.normalized()

	player.dash_to = player.global_position + dir * distance
	left = time
	cool = cooldown

	# Safe while dashing, robots also whiff while you dash.
	if health != null:
		health.invuln = maxf(health.invuln, safe_time)
