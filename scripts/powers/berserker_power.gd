class_name BerserkerPower
extends Power
# for 7 seconds every slash is a heavy cut: injects itself into slasher via a flag on player

@export var duration: float = 7.0

var _active_scene: Node = null
var _overlay: ColorRect = null


func _ready() -> void:
	label = "RAGE"
	cooldown_time = 20.0
	key = 7


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Player
	var juice := ctx.get("juice") as Juice
	if player == null:
		return

	# set a flag on the player node so slasher can read it
	player.set_meta("berserker_active", true)

	if juice != null:
		juice.shake(0.3, 0.3)

	_show_overlay()

	get_tree().create_timer(duration, true, false, true).timeout.connect(_end.bind(player))


func _end(player: Player) -> void:
	if is_instance_valid(player):
		player.remove_meta("berserker_active")
	_hide_overlay()


func _show_overlay() -> void:
	var hud := get_tree().current_scene.get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return

	_overlay = ColorRect.new()
	_overlay.name = "BerserkerFX"
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.color = Color(0.9, 0.05, 0.05, 0.0)
	layer.add_child(_overlay)

	# pulse red vignette
	var tw := create_tween().set_loops()
	tw.tween_property(_overlay, "color:a", 0.18, 0.4)
	tw.tween_property(_overlay, "color:a", 0.07, 0.4)
	_overlay.set_meta("_tween", tw)


func _hide_overlay() -> void:
	if _overlay == null or not is_instance_valid(_overlay):
		return
	var tw_ref = _overlay.get_meta("_tween", null)
	if tw_ref is Tween:
		(tw_ref as Tween).kill()
	var tw := create_tween()
	tw.tween_property(_overlay, "color:a", 0.0, 0.3)
	tw.tween_callback(_overlay.queue_free)
	_overlay = null
