class_name ComboChallenge
extends Node
# K turns on the combo challenge: it shows one combo you have never landed, with the keys to press
# (ComboSystem.found_ever, saved between sessions, so the progress is kept).
# Land it and it cheers, then shows the next one. Combos that use a hidden power are skipped.

const LANDED_SHOW := 1.4   # seconds the "LANDED" cheer stays before the next challenge

var on := false
var target := ""          # combo name being asked for, "" when none is left
var _recipe := ""         # power node names, "TimeStop+WarpStrike"
var _label: Label = null
var _cheer_until := 0.0   # real clock, while the cheer is showing


func _ready() -> void:
	var combos := get_parent().get_node_or_null("ComboSystem") as ComboSystem
	if combos != null:
		combos.combo_landed.connect(_on_combo_landed)


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey):
		return
	var k := ev as InputEventKey
	if k.pressed and not k.echo and k.keycode == KEY_K:
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	on = not on
	if on:
		pick_next()
	if _label != null:
		_label.visible = on
	_refresh()


# the first combo (pairs first, then three in a row) that is not landed yet and only uses shown powers
func pick_next() -> void:
	target = ""
	_recipe = ""
	var combos := get_parent().get_node_or_null("ComboSystem") as ComboSystem
	if combos == null:
		return
	for table in [ComboSystem.COMBOS, ComboSystem.TRIPLES]:
		for recipe in table:
			var combo_name: String = table[recipe]
			if combos.found_ever.has(combo_name) or not _all_shown(String(recipe)):
				continue
			target = combo_name
			_recipe = String(recipe)
			return


func _all_shown(recipe: String) -> bool:
	for power_name in recipe.split("+"):
		var p := get_parent().get_node_or_null(power_name) as Power
		if p == null or not p.enabled:
			return false
	return true


# "STOP (1) then WARP (8)"
func recipe_text(recipe: String) -> String:
	var steps: Array[String] = []
	for power_name in recipe.split("+"):
		var p := get_parent().get_node_or_null(power_name) as Power
		if p != null:
			steps.append("%s (%d)" % [p.label, p.key % 10])
	return " then ".join(steps)


func _on_combo_landed(combo_name: String) -> void:
	if not on or combo_name != target:
		return
	_build_label()
	if _label == null:
		return
	_label.text = "LANDED %s!" % combo_name.to_upper()
	_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.5))
	_cheer_until = Time.get_ticks_msec() / 1000.0 + LANDED_SHOW
	pick_next()


func _process(_d: float) -> void:
	if not on:
		return
	# a power of the asked combo was hidden in the POWERS panel: ask for another one
	if target != "" and not _all_shown(_recipe):
		pick_next()
		_refresh()
	# the cheer stays up for a moment, then the next challenge shows
	if _cheer_until > 0.0 and Time.get_ticks_msec() / 1000.0 >= _cheer_until:
		_cheer_until = 0.0
		_refresh()


func _refresh() -> void:
	if not on or _cheer_until > 0.0:
		return
	_build_label()
	if _label == null:
		return
	_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	var combos := get_parent().get_node_or_null("ComboSystem") as ComboSystem
	var found := combos.found_ever.size() if combos != null else 0
	var total := ComboSystem.COMBOS.size() + ComboSystem.TRIPLES.size()
	if target == "":
		# nothing left: either all found, or the rest need a hidden power
		if found >= total:
			_label.text = "ALL %d COMBOS FOUND" % total
		else:
			_label.text = "the combos left use a hidden power (SHOW them in the POWERS panel)"
		return
	_label.text = "TRY: %s = %s   (%d of %d found)" % [recipe_text(_recipe), target, found, total]


# top centre, under the rush label (330..380)
func _build_label() -> void:
	if _label != null and is_instance_valid(_label):
		return
	var layer := Power.scene_of(self).get_node_or_null("HUD/Controls") as CanvasLayer
	if layer == null:
		return
	_label = Label.new()
	_label.name = "ComboChallenge"
	_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_label.offset_left = -330.0
	_label.offset_right = 330.0
	_label.offset_top = 390.0
	_label.offset_bottom = 450.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	_label.add_theme_constant_override("outline_size", 7)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_label)
