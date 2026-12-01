class_name PowerLevels
extends Node
# kills credited to a power level it up (3, then 6, 9, 12 more): shorter cooldown and a LV tag on its button;
# at MAX the power's own on_maxed() bonus kicks in

const KILLS_PER_LEVEL := 3
const MAX_LEVEL := 5
const CD_CUT_PER_LEVEL := 0.12

@export var level_up_sound: AudioStream   # optional, plays on every level up (empty = silent)

var _level: Dictionary = {}      # Power -> int
var _kills: Dictionary = {}      # Power -> int
var _base_cd: Dictionary = {}    # Power -> float


func _ready() -> void:
	for c in get_parent().get_children():
		if c is Power:
			_level[c] = 1
			_kills[c] = 0
			_base_cd[c] = (c as Power).cooldown_time
	var tracker := get_parent().get_node_or_null("KillTracker") as KillTracker
	if tracker != null:
		tracker.kill_credited.connect(_on_kill)


func level_of(p: Power) -> int:
	return int(_level.get(p, 1))


func _on_kill(p: Power) -> void:
	var lv := level_of(p)
	if lv >= MAX_LEVEL:
		return
	_kills[p] = int(_kills.get(p, 0)) + 1
	if int(_kills[p]) < KILLS_PER_LEVEL * lv:
		return
	_kills[p] = 0
	lv += 1
	_level[p] = lv
	var base: float = _base_cd[p]
	p.cooldown_time = base * pow(1.0 - CD_CUT_PER_LEVEL, float(lv - 1))
	if lv >= MAX_LEVEL:
		p.on_maxed()
	_tag(p, lv)
	_announce(p, lv)
	Power.play_once(self, level_up_sound)


func _tag(p: Power, lv: int) -> void:
	if p.btn == null:
		return
	var tag := p.btn.get_node_or_null("LevelTag") as Label
	if tag == null:
		tag = Label.new()
		tag.name = "LevelTag"
		tag.anchor_left = 1.0
		tag.anchor_right = 1.0
		tag.offset_left = -34.0
		tag.offset_top = 2.0
		tag.offset_right = -4.0
		tag.offset_bottom = 18.0
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag.add_theme_font_size_override("font_size", 11)
		tag.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
		tag.add_theme_constant_override("outline_size", 4)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.btn.add_child(tag)
	tag.text = "MAX" if lv >= MAX_LEVEL else "LV " + str(lv)
	tag.add_theme_color_override("font_color", Color(1.0, 0.55, 0.2) if lv >= MAX_LEVEL else Color(0.6, 1.0, 0.6))

	# a maxed power keeps an orange border so it stands out at a glance
	if lv >= MAX_LEVEL and p.btn.get_node_or_null("MaxBorder") == null:
		var border := ReferenceRect.new()
		border.name = "MaxBorder"
		border.set_anchors_preset(Control.PRESET_FULL_RECT)
		border.border_color = Color(1.0, 0.55, 0.2, 0.9)
		border.border_width = 2.0
		border.editor_only = false
		border.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.btn.add_child(border)

	# button flash
	var bg := p.btn.get_node_or_null("BG") as ColorRect
	if bg != null:
		var tw := create_tween()
		tw.tween_property(bg, "color", Color(0.4, 1.0, 0.5, 0.95), 0.08)
		tw.tween_property(bg, "color", Color(0.1, 0.07, 0.05, 0.78), 0.4)


func _announce(p: Power, lv: int) -> void:
	var hud := Power.scene_of(self).get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return
	var lbl := Label.new()
	lbl.text = p.label + (" MAXED" if lv >= MAX_LEVEL else " LEVEL " + str(lv))
	lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	lbl.offset_left = -220.0
	lbl.offset_right = 220.0
	lbl.offset_top = 280.0   # below the WAVE banner and the orb popup
	lbl.offset_bottom = 315.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
	lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.12, 0.0))
	lbl.add_theme_constant_override("outline_size", 7)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(lbl)
	var tw := create_tween()
	tw.tween_interval(0.7)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.5)
	tw.tween_callback(lbl.queue_free)
