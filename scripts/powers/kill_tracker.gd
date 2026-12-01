class_name KillTracker
extends Node
# credits each enemy death to the power used in the last few seconds and shows a kill badge on its button

signal kill_credited(p: Power)

const CREDIT_WINDOW := 4.0

var _kill_counts: Dictionary = {}   # Power -> int
var _last_power: Power = null
var _last_time := -100.0
var _hooked := false


func _ready() -> void:
	for c in get_parent().get_children():
		if c is Power:
			_kill_counts[c] = 0
			c.activated.connect(_on_activated.bind(c))


func _process(_d: float) -> void:
	if _hooked:
		return
	var scene := Power.scene_of(self)
	if scene == null or scene.get("boot_done") != true:
		return
	var spawner := scene.get_node_or_null("Dummies") as DummySpawner
	if spawner == null:
		return
	_hooked = true
	for c in spawner.get_children():
		_hook(c)
	spawner.child_entered_tree.connect(_hook)


func _hook(n: Node) -> void:
	if n is CyborgDummy and not n.destroyed.is_connected(_on_destroyed):
		n.destroyed.connect(_on_destroyed)


func kills_of(p: Power) -> int:
	return int(_kill_counts.get(p, 0))


func _on_activated(p: Power) -> void:
	_last_power = p
	_last_time = Time.get_ticks_msec() / 1000.0


func _on_destroyed() -> void:
	if _last_power == null:
		return
	if Time.get_ticks_msec() / 1000.0 - _last_time > CREDIT_WINDOW:
		return
	_kill_counts[_last_power] = int(_kill_counts.get(_last_power, 0)) + 1
	_refresh_badge(_last_power)
	kill_credited.emit(_last_power)


func _refresh_badge(p: Power) -> void:
	if p.btn == null:
		return
	var badge := p.btn.get_node_or_null("KillBadge") as Label
	if badge == null:
		badge = Label.new()
		badge.name = "KillBadge"
		badge.anchor_left = 1.0
		badge.anchor_top = 1.0
		badge.anchor_right = 1.0
		badge.anchor_bottom = 1.0
		badge.offset_left = -30.0
		badge.offset_top = -18.0
		badge.offset_right = -3.0
		badge.offset_bottom = -2.0
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.add_theme_font_size_override("font_size", 11)
		badge.add_theme_color_override("font_color", Color(1.0, 0.95, 0.5))
		badge.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
		badge.add_theme_constant_override("outline_size", 4)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.btn.add_child(badge)
	badge.text = str(_kill_counts[p])
	badge.pivot_offset = Vector2(14, 8)
	badge.scale = Vector2(1.5, 1.5)
	create_tween().tween_property(badge, "scale", Vector2.ONE, 0.12)
