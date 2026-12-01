class_name MultiKill
extends Node
# kills close together in time chain into DOUBLE, TRIPLE, QUAD and MASSACRE callouts

const CHAIN_GAP := 1.2   # seconds allowed between kills to keep the chain going
const NAMES := ["", "", "DOUBLE KILL", "TRIPLE KILL", "QUAD KILL", "MASSACRE"]
const COLORS := [Color.WHITE, Color.WHITE,
	Color(1.0, 0.9, 0.4), Color(1.0, 0.7, 0.25), Color(1.0, 0.45, 0.2), Color(1.0, 0.2, 0.25)]

var best_chain := 0   # longest streak this session, shown in the help panel
var _chain := 0
var _last_kill := -100.0
var _hooked := false
var _label: Label = null
var _tw: Tween = null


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
	if n is CyborgDummy and not n.destroyed.is_connected(_on_kill):
		n.destroyed.connect(_on_kill)


func _on_kill() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_kill <= CHAIN_GAP:
		_chain += 1
	else:
		_chain = 1
	_last_kill = now
	best_chain = maxi(best_chain, _chain)
	if _chain >= 2:
		_show(mini(_chain, NAMES.size() - 1))


func _show(step: int) -> void:
	var hud := Power.scene_of(self).get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return

	# reuse one label so a fast chain replaces the text instead of stacking
	if _label == null or not is_instance_valid(_label):
		_label = Label.new()
		_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_label.offset_left = -250.0
		_label.offset_right = 250.0
		_label.offset_top = 70.0
		_label.offset_bottom = 120.0
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.add_theme_font_size_override("font_size", 40)
		_label.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.0))
		_label.add_theme_constant_override("outline_size", 10)
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label.pivot_offset = Vector2(250, 25)
		layer.add_child(_label)

	_label.text = NAMES[step]
	_label.add_theme_color_override("font_color", COLORS[step])
	_label.modulate.a = 1.0
	_label.scale = Vector2(1.5, 1.5)
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = _label.create_tween()
	_tw.tween_property(_label, "scale", Vector2.ONE, 0.12)
	_tw.tween_interval(0.9)
	_tw.tween_property(_label, "modulate:a", 0.0, 0.4)
