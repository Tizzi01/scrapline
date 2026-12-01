class_name PowerFlash
extends Node
# brief colored vignette flash when any power activates

const COLORS := {
	"TimeStop":      Color(0.30, 0.70, 1.00, 0.18),
	"ShadowStep":    Color(0.30, 0.10, 0.80, 0.18),
	"BlackHole":     Color(0.50, 0.00, 1.00, 0.22),
	"Nuke":          Color(1.00, 0.50, 0.00, 0.25),
	"GroundSlam":    Color(0.80, 0.50, 0.10, 0.20),
	"ChainLightning":Color(0.40, 0.90, 1.00, 0.18),
	"Berserker":     Color(1.00, 0.10, 0.10, 0.22),
	"WarpStrike":    Color(0.60, 0.00, 1.00, 0.18),
	"VoidPull":      Color(0.00, 0.30, 0.80, 0.22),
	"Shield":        Color(0.40, 0.85, 1.00, 0.16),
}


func _ready() -> void:
	for c in get_parent().get_children():
		if c is Power:
			c.activated.connect(_on_activated.bind(c.name))


func _on_activated(power_name: String) -> void:
	var col: Color = COLORS.get(power_name, Color(1.0, 1.0, 1.0, 0.15))
	_flash(col)


func _flash(col: Color) -> void:
	var hud := get_tree().current_scene.get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return

	var rect := ColorRect.new()
	rect.color = col
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# render behind combo label but above gameplay
	layer.add_child(rect)
	layer.move_child(rect, 0)

	var tw := create_tween()
	tw.tween_property(rect, "color:a", 0.0, 0.28)
	tw.tween_callback(rect.queue_free)
