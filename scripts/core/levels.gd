class_name Levels
extends RefCounted

const SAVE_PATH := "user://levels.cfg"
const CHAPTERS := [["JUNKYARD", "res://scenes/main.tscn"], ["FOUNDRY", "res://scenes/main3.tscn"], ["DOCKS", ""], ["CRUSHER", ""]]
const PER_CHAPTER := 5
const STARS := 3

static var chapter := 0
static var pending := -1   # -1 = free play
static var _stars := {}
static var _loaded := false


static func kills_needed(level: int) -> int:
	return 6 + 4 * level


static func stars(ch: int, level: int) -> int:
	_load()
	return int(_stars.get("%d_%d" % [ch, level], 0))


static func unlocked(ch: int, level: int) -> bool:
	return level == 1 or stars(ch, level - 1) > 0


static func set_stars(ch: int, level: int, n: int) -> void:
	_load()
	var key := "%d_%d" % [ch, level]
	_stars[key] = maxi(int(_stars.get(key, 0)), clampi(n, 0, STARS))
	_save()


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not Progress.save_enabled:
		return
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK or not cfg.has_section("stars"):
		return
	for key in cfg.get_section_keys("stars"):
		_stars[key] = int(cfg.get_value("stars", key, 0))


static func _save() -> void:
	if not Progress.save_enabled:
		return
	var cfg := ConfigFile.new()
	for key in _stars:
		cfg.set_value("stars", key, _stars[key])
	cfg.save(SAVE_PATH)


static func chapter_open(ch: int) -> bool:
	return ch == 0   # only the junkyard is built


static func level_open(ch: int, lv: int) -> bool:
	return chapter_open(ch) and lv == 1   # the rest say soon
