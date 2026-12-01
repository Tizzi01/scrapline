class_name KillTracker
extends Node
# watches enemy alive states, credits kills to the most recently activated power,
# and shows a running kill count on each power's HUD button

var _kill_counts: Dictionary = {}   # Power node -> int
var _last_power: Power = null
var _prev_alive: Dictionary = {}     # Node -> bool
var _spawner: DummySpawner = null
var _boot_done := false


func _ready() -> void:
	for c in get_parent().get_children():
		if c is Power:
			_kill_counts[c] = 0
			c.activated.connect(_on_activated.bind(c))


func _on_activated(p: Power) -> void:
	_last_power = p


func _process(_d: float) -> void:
	if not _boot_done:
		var scene := get_tree().current_scene
		if scene == null or scene.get("boot_done") != true:
			return
		_boot_done = true
		_spawner = get_tree().current_scene.get_node_or_null("Dummies") as DummySpawner

	if _spawner == null or _last_power == null:
		return

	for e in _spawner.all():
		if not is_instance_valid(e):
			continue
		var was: bool = _prev_alive.get(e, true)
		var now: bool = e.alive
		if was and not now:
			# enemy just died — credit the last power used
			_kill_counts[_last_power] = _kill_counts.get(_last_power, 0) + 1
			_refresh_badge(_last_power)
		_prev_alive[e] = now


func _refresh_badge(p: Power) -> void:
	if p.btn == null:
		return
	var count: int = _kill_counts.get(p, 0)
	var badge := p.btn.get_node_or_null("KillBadge") as Label
	if badge == null:
		badge = Label.new()
		badge.name = "KillBadge"
		badge.anchor_left = 1.0
		badge.anchor_top = 1.0
		badge.anchor_right = 1.0
		badge.anchor_bottom = 1.0
		badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
		badge.offset_left = -26.0
		badge.offset_top = -18.0
		badge.offset_right = -2.0
		badge.offset_bottom = -2.0
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.add_theme_font_size_override("font_size", 11)
		badge.add_theme_color_override("font_color", Color(1.0, 0.95, 0.5))
		badge.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
		badge.add_theme_constant_override("outline_size", 4)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.btn.add_child(badge)
	badge.text = str(count)
	# brief scale pop on new kill
	badge.scale = Vector2(1.4, 1.4)
	create_tween().tween_property(badge, "scale", Vector2(1.0, 1.0), 0.12)
