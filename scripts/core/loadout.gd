extends RefCounted
class_name Loadout
# what the player fights with, fists first

const SAVE_PATH := "user://loadout.cfg"
# name, scrap price, level needed, 0 level = not in the game yet
const WEAPONS := [["FISTS", 0, 1], ["KATANA", 60, 2], ["BIG SWORD", 120, 3], ["BIG GUN", 200, 4]]

static var picked := 0
static var _owned := [true, false, false, false]
static var _loaded := false

static func name_of(i: int) -> String:
	return WEAPONS[i][0]

static func price(i: int) -> int:
	return WEAPONS[i][1]

static func soon(i: int) -> bool:
	return WEAPONS[i][2] == 0

static func owned(i: int) -> bool:
	_load()
	return _owned[i]

static func can_buy(i: int, level: int) -> bool:
	return not soon(i) and not owned(i) and level >= WEAPONS[i][2] and Wallet.balance() >= price(i)

static func buy(i: int, level: int) -> bool:
	if not can_buy(i, level) or not Wallet.spend(price(i)):
		return false
	_owned[i] = true
	_save()
	return true

static func pick(i: int) -> void:
	if not owned(i):
		return
	picked = i
	_save()

static func fists() -> bool:
	_load()
	return picked == 0 and Progress.save_enabled   # tests swing the sword

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not Progress.save_enabled:
		return
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	picked = int(cfg.get_value("loadout", "picked", 0))
	for i in WEAPONS.size():
		_owned[i] = i == 0 or bool(cfg.get_value("loadout", "own_%d" % i, false))

static func _save() -> void:
	if not Progress.save_enabled:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("loadout", "picked", picked)
	for i in WEAPONS.size():
		cfg.set_value("loadout", "own_%d" % i, _owned[i])
	cfg.save(SAVE_PATH)
