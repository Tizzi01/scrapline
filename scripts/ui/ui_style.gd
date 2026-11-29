class_name UIStyle
extends RefCounted
# Fonts, sizes and the gui theme, 1 dp is about 2.62 px in the 1080 wide layout.

const DP := 2.62
const INK := Color(0.93, 0.90, 0.84)
const MUTED := Color(0.66, 0.62, 0.58)
const BG := Color(0.06, 0.055, 0.06)

static var _theme: Theme
static var _bold: FontVariation


static func accent() -> Color:
	return JunkTheme.get_default().accent


static func bold(spacing := 0) -> Font:
	var fv := FontVariation.new()
	fv.base_font = load("res://art/fonts/ui_bold.ttf")
	fv.spacing_glyph = spacing
	return fv


static func regular() -> Font:
	return load("res://art/fonts/ui.ttf")


# Built once, then cached.
static func gui_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = regular()
	t.default_font_size = 34
	var b := bold(1)

	# Buttons.
	for kind in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.17, 0.155, 0.15, 0.96)
		if kind == "hover":
			sb.bg_color = Color(0.22, 0.2, 0.19, 0.96)
		if kind == "pressed":
			sb.bg_color = accent().darkened(0.45)
		if kind == "focus":
			sb.draw_center = false
		sb.set_corner_radius_all(18)
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
		t.set_stylebox(kind, "Button", sb)
	t.set_font("font", "Button", b)
	t.set_font_size("font_size", "Button", 34)
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", INK)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_color", "Label", INK)

	# Text boxes.
	var te := StyleBoxFlat.new()
	te.bg_color = Color(0, 0, 0, 0.45)
	te.set_corner_radius_all(12)
	te.content_margin_left = 16
	te.content_margin_right = 16
	te.content_margin_top = 8
	te.content_margin_bottom = 8
	t.set_stylebox("normal", "TextEdit", te)
	t.set_stylebox("read_only", "TextEdit", te)
	t.set_stylebox("focus", "TextEdit", te)
	t.set_color("font_readonly_color", "TextEdit", INK)
	t.set_color("font_color", "TextEdit", INK)
	t.set_color("selection_color", "TextEdit", accent().darkened(0.3))
	t.set_font_size("font_size", "TextEdit", 30)

	_theme = t
	return t


# Left and bottom safe-area insets (round corners, gesture bar) in layout px.
static func bottom_left_inset(vp: Vector2) -> Vector2:
	var out := Vector2.ZERO
	var win := DisplayServer.window_get_size()
	if win.x > 0 and DisplayServer.get_name() != "headless":
		var safe := DisplayServer.get_display_safe_area()
		var scr := DisplayServer.screen_get_size()
		var k := vp.x / float(win.x)  # Screen px to layout px.
		out.x = maxf(0.0, safe.position.x) * k
		out.y = maxf(0.0, float(scr.y - safe.end.y)) * k if OS.has_feature("mobile") else 0.0
	if OS.has_feature("mobile"):
		out.y = maxf(out.y, 16.0 * DP)  # Always a little gap on phones.
	return out


# Top inset (status bar, camera hole) in layout px.
static func top_inset(vp: Vector2) -> float:
	var top := 0.0
	var win := DisplayServer.window_get_size()
	if win.x > 0 and DisplayServer.get_name() != "headless":
		var safe := DisplayServer.get_display_safe_area()
		top = maxf(0.0, safe.position.y) * vp.x / float(win.x)
	if OS.has_feature("mobile"):
		top = maxf(top, 28.0 * DP)
	return top + 12.0 * DP
