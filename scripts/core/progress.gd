class_name Progress
extends Node
# xp and levels, saved to a cfg

signal gained(xp: int, at: Vector3)
signal leveled(level: int)

const SAVE_PATH := "user://progress.cfg"
const Upgrades := preload("res://scripts/core/upgrades.gd")
static var save_enabled := true   # tests turn this off

@export var xp_per_kill := 10
@export var perfect_bonus := 10   # cut mid swing
@export var first_level_xp := 40
@export var step_per_level := 20

var level := 1
var xp := 0
var total_xp := 0
var kills := 0

var _label: Label
var _bar: ColorRect
var _bar_back: ColorRect
var _banner: Label


func _ready() -> void:
	_load()
	var spawner := get_node_or_null("../Dummies") as DummySpawner
	if spawner != null:
		spawner.spawned.connect(_watch)
	for r in get_tree().get_nodes_in_group("enemy"):
		_watch(r)


func _process(_d: float) -> void:
	if _label != null:
		return
	var scene := get_parent()
	if scene.get("boot_done") != true:
		return
	var layer := scene.get_node_or_null("HUD/Combat") as CanvasLayer
	if layer == null:
		return
	_build_hud(layer)


func xp_to_next() -> int:
	return first_level_xp + step_per_level * (level - 1)


func _watch(r: Node) -> void:
	if r is CyborgDummy and not r.has_meta("progress"):
		r.set_meta("progress", true)
		r.destroyed.connect(_on_kill.bind(r))


func _on_kill(r: Node3D) -> void:
	var brain := r.get_node_or_null("RobotAttack") as RobotAttack
	var perfect := brain != null and brain.state in [RobotAttack.State.WINDUP, RobotAttack.State.SWING]
	kills += 1
	add_xp(xp_per_kill + (perfect_bonus if perfect else 0), r.global_position)
	Wallet.add(int((Wallet.PER_KILL + (Wallet.PERFECT_BONUS if perfect else 0)) * Upgrades.scrap_mult()))


func add_xp(amount: int, at := Vector3.ZERO) -> void:
	xp += amount
	total_xp += amount
	gained.emit(amount, at)

	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		leveled.emit(level)
		Sfx.play(self, "levelup", 0.0)
		_show_level_up()
		_heal()

	_refresh()
	_save()


func _heal() -> void:
	var health := get_node_or_null("../Player/HingeHealth") as HingeHealth
	if health == null or not health.alive:
		return
	health.hp = health.settings.max_hp
	health.changed.emit(health.hp, health.settings.max_hp)


static func peek_caption() -> String:
	if not save_enabled:
		return ""
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return ""
	var lv := int(cfg.get_value("progress", "level", 1))
	var k := int(cfg.get_value("progress", "kills", 0))
	return "level %d, %d robots scrapped" % [lv, k]

static func peek_level() -> int:
	if not save_enabled:
		return 1
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return 1
	return int(cfg.get_value("progress", "level", 1))


func _load() -> void:
	if not save_enabled:
		return
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	level = maxi(1, int(cfg.get_value("progress", "level", 1)))
	xp = maxi(0, int(cfg.get_value("progress", "xp", 0)))
	total_xp = maxi(0, int(cfg.get_value("progress", "total_xp", 0)))
	kills = maxi(0, int(cfg.get_value("progress", "kills", 0)))


func _save() -> void:
	if not save_enabled:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "level", level)
	cfg.set_value("progress", "xp", xp)
	cfg.set_value("progress", "total_xp", total_xp)
	cfg.set_value("progress", "kills", kills)
	cfg.save(SAVE_PATH)


func _build_hud(layer: CanvasLayer) -> void:
	_label = Label.new()
	_label.name = "Level"
	_label.offset_left = 16.0
	_label.offset_top = 152.0
	_label.offset_right = 420.0
	_label.offset_bottom = 180.0
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	_label.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	_label.add_theme_constant_override("outline_size", 8)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_label)

	_bar_back = ColorRect.new()
	_bar_back.name = "LevelBarBack"
	_bar_back.position = Vector2(16, 184)
	_bar_back.size = Vector2(160, 8)
	_bar_back.color = Color(0.1, 0.07, 0.05, 0.7)
	_bar_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_bar_back)

	_bar = ColorRect.new()
	_bar.name = "LevelBar"
	_bar.position = Vector2(16, 184)
	_bar.size = Vector2(0, 8)
	_bar.color = Color(1.0, 0.85, 0.5)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_bar)

	_banner = Label.new()
	_banner.name = "LevelBanner"
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.position = Vector2(-220, 230)
	_banner.size = Vector2(440, 80)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 52)
	_banner.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	_banner.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	_banner.add_theme_constant_override("outline_size", 14)
	_banner.modulate.a = 0.0
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_banner)
	_refresh()


func _refresh() -> void:
	if _label == null:
		return
	_label.text = "LV %d   %d / %d   %d SCRAP" % [level, xp, xp_to_next(), Wallet.balance()]
	_bar.size.x = 160.0 * clampf(float(xp) / float(xp_to_next()), 0.0, 1.0)


func _show_level_up() -> void:
	if _banner == null:
		return
	_banner.text = "LEVEL %d" % level
	_banner.modulate.a = 1.0
	_banner.scale = Vector2(1.3, 1.3)
	_banner.pivot_offset = _banner.size / 2.0
	var tw := create_tween()
	tw.tween_property(_banner, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.0)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.5)
