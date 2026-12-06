class_name Wallet
extends RefCounted
# scrap = the coins

const SAVE_PATH := "user://wallet.cfg"
const PER_KILL := 5
const PERFECT_BONUS := 5

static var _balance := -1   # -1 = not loaded yet


static func balance() -> int:
	if _balance < 0:
		_load()
	return _balance


static func add(n: int) -> void:
	_balance = balance() + maxi(0, n)
	_save()


static func spend(n: int) -> bool:
	if n < 0 or balance() < n:
		return false
	_balance -= n
	_save()
	return true


static func _load() -> void:
	_balance = 0
	if not Progress.save_enabled:
		return
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		_balance = maxi(0, int(cfg.get_value("wallet", "scrap", 0)))


static func _save() -> void:
	if not Progress.save_enabled:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("wallet", "scrap", _balance)
	cfg.save(SAVE_PATH)
