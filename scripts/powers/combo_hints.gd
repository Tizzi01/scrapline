class_name ComboHints
extends Node
# after a power fires, the buttons that would finish a combo glow gold until the window closes

const GLOW := Color(1.0, 0.8, 0.2, 0.95)

var _glowing: Array[Power] = []
var _ends_at := 0.0   # real seconds, same clock ComboSystem uses (hit-stop must not stretch the glow)


func _ready() -> void:
	for c in get_parent().get_children():
		if c is Power:
			c.activated.connect(_on_power.bind(c))


func _on_power(_fired: Power) -> void:
	_clear()
	# ComboSystem is an earlier sibling, so it has already counted this power: ask it what comes next
	var combos := get_parent().get_node_or_null("ComboSystem") as ComboSystem
	if combos == null:
		return
	for node_name in combos.next_options():
		var follow := get_parent().get_node_or_null(node_name) as Power
		if follow != null and follow.btn != null:
			_set_glow(follow, true)
			_glowing.append(follow)
	_ends_at = Time.get_ticks_msec() / 1000.0 + ComboSystem.WINDOW


func _process(_delta: float) -> void:
	if _glowing.is_empty():
		return
	if Time.get_ticks_msec() / 1000.0 >= _ends_at:
		_clear()
		return
	# gentle pulse so it reads as "press me"
	var a := 0.55 + 0.45 * sin(Time.get_ticks_msec() / 1000.0 * 10.0)
	for p in _glowing:
		var ring := p.btn.get_node_or_null("ComboGlow") as ReferenceRect
		if ring != null:
			ring.border_color = Color(GLOW.r, GLOW.g, GLOW.b, a)


func _clear() -> void:
	for p in _glowing:
		if is_instance_valid(p):
			_set_glow(p, false)
	_glowing.clear()


func _set_glow(p: Power, on: bool) -> void:
	var ring := p.btn.get_node_or_null("ComboGlow") as ReferenceRect
	if ring == null:
		ring = ReferenceRect.new()
		ring.name = "ComboGlow"
		ring.set_anchors_preset(Control.PRESET_FULL_RECT)
		ring.border_width = 3.0
		ring.editor_only = false
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.btn.add_child(ring)
	ring.border_color = GLOW
	ring.visible = on
