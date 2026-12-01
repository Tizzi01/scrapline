class_name TimeStopPower
extends Power
# freeze all enemies, hinge keeps moving, inverted-colour ripple on screen

@export var duration: float = 3.0

var _overlay: ColorRect = null
var _frozen: Array[Node] = []


func _ready() -> void:
	label = "STOP"
	cooldown_time = 6.0
	key = 1


func _activate(ctx: Dictionary) -> void:
	# freeze every robot
	_frozen.clear()
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node:
			(e as Node).process_mode = Node.PROCESS_MODE_DISABLED
			_frozen.append(e as Node)

	# also pause the attack director + wave director so timers don't tick
	var scene := ctx.get("scene") as Node
	if scene != null:
		for nm in ["AttackDirector", "WaveDirector"]:
			var n := scene.get_node_or_null(nm)
			if n != null:
				n.process_mode = Node.PROCESS_MODE_DISABLED
				_frozen.append(n)

	_show_overlay()

	# unfreeze after duration (real time, bypasses time_scale)
	get_tree().create_timer(duration, true, false, true).timeout.connect(_thaw)


func _thaw() -> void:
	for n in _frozen:
		if is_instance_valid(n):
			n.process_mode = Node.PROCESS_MODE_INHERIT
	_frozen.clear()
	_hide_overlay()


# full-screen colour-invert overlay so it reads as "time stopped"
func _show_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		return
	var hud := get_tree().current_scene.get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return

	_overlay = ColorRect.new()
	_overlay.name = "TimeStopFX"
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# invert shader
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float strength : hint_range(0.0, 1.0) = 0.35;
void fragment() {
	vec4 col = texture(TEXTURE, UV);
	COLOR = vec4(mix(col.rgb, vec3(1.0 - col.r * 0.5, 1.0 - col.g * 0.5, col.b * 1.4 + 0.1), strength), 0.22);
}
"""
	mat.shader = sh
	_overlay.material = mat

	# a plain tint behind the shader so it's visible even without the texture
	_overlay.color = Color(0.05, 0.05, 0.25, 0.22)

	layer.add_child(_overlay)

	# fade in
	_overlay.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_overlay, "modulate:a", 1.0, 0.18)


func _hide_overlay() -> void:
	if _overlay == null or not is_instance_valid(_overlay):
		return
	var tw := create_tween()
	tw.tween_property(_overlay, "modulate:a", 0.0, 0.3)
	tw.tween_callback(_overlay.queue_free)
	_overlay = null
