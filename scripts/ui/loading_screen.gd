class_name LoadingScreen
extends CanvasLayer
## Minimal loading screen: dark background, SCRAPLINE in Oswald Bold, a thin progress bar and the.
## Name of the step running. HONEST: main.gd moves the bar only when a real build step finishes.
## (ground, each batch of props, the dummy, each batch of shaders warmed). The bar eases toward the.
## Real value but never runs ahead of it.

var bg: ColorRect
var title: Label
var bar_bg: ColorRect
var bar: ColorRect
var step_label: Label
var steps_seen: Array[String] = []   ## Every step name shown (tests).
var progress := 0.0
var _shown := 0.0
const BAR_W := 440.0


func _ready() -> void:
	layer = 100
	bg = ColorRect.new()
	bg.color = UIStyle.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)
	title = Label.new()
	title.text = "SCRAPLINE"
	title.add_theme_font_override("font", UIStyle.bold(14))
	title.add_theme_font_size_override("font_size", 150)
	title.add_theme_color_override("font_color", UIStyle.INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_CENTER)
	title.anchor_left = 0.0
	title.anchor_right = 1.0
	title.offset_left = 0
	title.offset_right = 0
	title.offset_top = -150
	title.offset_bottom = 60
	bg.add_child(title)
	bar_bg = ColorRect.new()
	bar_bg.color = Color(1, 1, 1, 0.10)
	bar_bg.anchor_left = 0.5
	bar_bg.anchor_right = 0.5
	bar_bg.anchor_top = 0.5
	bar_bg.anchor_bottom = 0.5
	bar_bg.offset_left = -BAR_W * 0.5
	bar_bg.offset_right = BAR_W * 0.5
	bar_bg.offset_top = 110
	bar_bg.offset_bottom = 116
	bg.add_child(bar_bg)
	bar = ColorRect.new()
	bar.color = UIStyle.accent()
	bar.position = Vector2.ZERO
	bar.size = Vector2(0, 6)
	bar_bg.add_child(bar)
	step_label = Label.new()
	step_label.add_theme_font_size_override("font_size", 30)
	step_label.add_theme_color_override("font_color", UIStyle.MUTED)
	step_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	step_label.anchor_left = 0.0
	step_label.anchor_right = 1.0
	step_label.anchor_top = 0.5
	step_label.anchor_bottom = 0.5
	step_label.offset_top = 134
	step_label.offset_bottom = 180
	bg.add_child(step_label)


func set_progress(p: float) -> void:
	progress = clampf(p, progress, 1.0)


## The real build step running now (small text under the bar).
func set_step(text: String) -> void:
	steps_seen.append(text)
	if step_label != null:
		step_label.text = text


func _process(delta: float) -> void:
	_shown = move_toward(_shown, progress, delta * 2.5)
	if bar != null:
		bar.size = Vector2(BAR_W * _shown, 6)


## Fill the bar, then fade out and remove the screen.
func finish() -> void:
	progress = 1.0
	while _shown < 0.999:
		await get_tree().process_frame
	var tw := create_tween()
	tw.tween_property(bg, "modulate:a", 0.0, 0.35)
	await tw.finished
	queue_free()
