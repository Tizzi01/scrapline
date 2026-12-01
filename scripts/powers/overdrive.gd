class_name Overdrive
extends Node
# kills fill a meter; when full, Q or a tap fires OVERDRIVE: no cooldowns for a few seconds

@export var kills_to_fill: int = 8
@export var duration: float = 6.0
@export var fire_sound: AudioStream   # optional, plays when overdrive fires (empty = silent)

const METER_W := 226.0
const METER_H := 22.0
const GOLD := Color(1.0, 0.8, 0.2)

var _charge := 0.0      # 0..1
var _active := false
var _left := 0.0
var _hooked := false

var _wrap: Control = null
var _fill: ColorRect = null
var _lbl: Label = null
var _tint: ColorRect = null
var _tint_tw: Tween = null


func _ready() -> void:
	Power.overdrive = false


func _exit_tree() -> void:
	Power.overdrive = false


func _process(delta: float) -> void:
	if not _hooked:
		_try_hook()
		return

	if _active:
		_left -= delta
		_charge = clampf(_left / duration, 0.0, 1.0)
		if _left <= 0.0:
			_end()
	_refresh()


func _try_hook() -> void:
	var scene := Power.scene_of(self)
	if scene == null or scene.get("boot_done") != true:
		return
	var spawner := scene.get_node_or_null("Dummies") as DummySpawner
	var hud := scene.get_node_or_null("HUD") as Node
	if spawner == null or hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return
	_hooked = true
	Power.watch_kills(spawner, _on_kill)
	_build_ui(layer)


func _on_kill() -> void:
	add_charge(1.0)


# kills add 1, a landed combo adds 2 (ComboSystem calls this)
func add_charge(kills: float) -> void:
	if _active:
		return
	var was_full := _charge >= 1.0
	_charge = minf(1.0, _charge + kills / float(kills_to_fill))
	if _charge >= 1.0 and not was_full and _lbl != null:
		# just became full: pop the label
		_lbl.pivot_offset = Vector2(METER_W * 0.5, METER_H * 0.5)
		_lbl.scale = Vector2(1.3, 1.3)
		create_tween().tween_property(_lbl, "scale", Vector2.ONE, 0.15)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
		if (ev as InputEventKey).keycode == KEY_Q:
			if fire():
				get_viewport().set_input_as_handled()


func fire() -> bool:
	if _active or _charge < 1.0:
		return false
	_active = true
	_left = duration
	Power.overdrive = true
	for c in get_parent().get_children():
		if c is Power:
			(c as Power).reset_cooldown()

	var juice := Power.scene_of(self).get_node_or_null("Slash/Juice") as Juice
	if juice != null:
		juice.shake(0.5, 0.6)
	_banner()
	_start_tint()
	Power.play_once(self, fire_sound)
	return true


func _end() -> void:
	_active = false
	_charge = 0.0
	Power.overdrive = false
	if _tint_tw != null:
		_tint_tw.kill()
	if _tint != null:
		var tw := create_tween()
		tw.tween_property(_tint, "color:a", 0.0, 0.3)


func _build_ui(layer: CanvasLayer) -> void:
	_wrap = Control.new()
	_wrap.name = "OverdriveMeter"
	_wrap.anchor_left = 0.0
	_wrap.anchor_top = 1.0
	_wrap.anchor_right = 0.0
	_wrap.anchor_bottom = 1.0
	_wrap.offset_left = 10.0
	_wrap.offset_right = 10.0 + METER_W
	# sit just above the power grid, and follow it when it moves or grows (BUTTON SIZE slider)
	var bar := get_parent() as PowerBar
	_place()
	if bar != null:
		bar.layout_changed.connect(_place)
	_wrap.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(_wrap)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.1, 0.07, 0.05, 0.78)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wrap.add_child(bg)

	_fill = ColorRect.new()
	_fill.anchor_left = 0.0
	_fill.anchor_top = 0.0
	_fill.anchor_right = 0.0
	_fill.anchor_bottom = 1.0
	_fill.offset_left = 2.0
	_fill.offset_top = 2.0
	_fill.offset_bottom = -2.0
	_fill.color = GOLD
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wrap.add_child(_fill)

	_lbl = Label.new()
	_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl.add_theme_font_size_override("font_size", 13)
	_lbl.add_theme_color_override("font_color", Color(1.0, 0.97, 0.88))
	_lbl.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	_lbl.add_theme_constant_override("outline_size", 5)
	_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wrap.add_child(_lbl)

	_tint = ColorRect.new()
	_tint.name = "OverdriveTint"
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint.color = Color(1.0, 0.75, 0.1, 0.0)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# the gold tint goes in the HUD's effects layer: under the buttons, and still there in photo mode
	var fx := Power.fx_layer(self)
	(fx if fx != null else layer).add_child(_tint)

	_wrap.gui_input.connect(_on_meter_input)
	if bar != null:
		bar.add_blocker(_wrap)   # tapping the meter must not also swing the blade
	_refresh()


func _place() -> void:
	if _wrap == null:
		return
	var bar := get_parent() as PowerBar
	var above := (bar.grid_height if bar != null and bar.grid_height > 0.0 else 238.0) + 12.0
	_wrap.offset_top = -(above + METER_H)
	_wrap.offset_bottom = -above


func _on_meter_input(ev: InputEvent) -> void:
	var pressed := false
	if ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
		pressed = true
	elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		pressed = true
	if pressed and fire():
		_wrap.accept_event()


func _refresh() -> void:
	if _fill == null:
		return
	_fill.offset_right = 2.0 + (METER_W - 4.0) * _charge
	if _active:
		_lbl.text = "OVERDRIVE  %.1f" % maxf(_left, 0.0)
		var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 80.0)
		_fill.color = Color(1.0, 0.85 * pulse + 0.1, 0.2)
	elif _charge >= 1.0:
		# phones have no Q key: the meter itself is the button there
		_lbl.text = "OVERDRIVE READY  TAP" if OS.has_feature("mobile") else "OVERDRIVE READY  Q"
		var blink := 0.7 + 0.3 * sin(Time.get_ticks_msec() / 120.0)
		_fill.color = Color(1.0, 0.8, 0.2) * blink
	else:
		_lbl.text = "OVERDRIVE  %d / %d" % [roundi(_charge * kills_to_fill), kills_to_fill]
		_fill.color = Color(0.75, 0.6, 0.25)


func _banner() -> void:
	var hud := Power.scene_of(self).get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return
	var lbl := Label.new()
	lbl.text = "OVERDRIVE"
	lbl.set_anchors_preset(Control.PRESET_CENTER)
	lbl.offset_left = -300.0
	lbl.offset_right = 300.0
	lbl.offset_top = -120.0
	lbl.offset_bottom = -40.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 64)
	lbl.add_theme_color_override("font_color", GOLD)
	lbl.add_theme_color_override("font_outline_color", Color(0.15, 0.05, 0.0))
	lbl.add_theme_constant_override("outline_size", 12)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.pivot_offset = Vector2(300.0, 40.0)
	layer.add_child(lbl)
	lbl.scale = Vector2(1.6, 1.6)
	var tw := create_tween()
	tw.tween_property(lbl, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.9)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.5)
	tw.tween_callback(lbl.queue_free)


func _start_tint() -> void:
	if _tint == null:
		return
	if _tint_tw != null:
		_tint_tw.kill()
	_tint.color.a = 0.22
	_tint_tw = create_tween().set_loops()
	_tint_tw.tween_property(_tint, "color:a", 0.08, 0.35)
	_tint_tw.tween_property(_tint, "color:a", 0.2, 0.35)
