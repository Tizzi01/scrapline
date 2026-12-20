extends RefCounted
# permanent upgrades bought with scrap, saved to a cfg
# referenced by preload (not a global class_name) so a cold exe boot
# resolves it without needing the editor's class cache rebuilt

const SAVE_PATH := "user://upgrades.cfg"
const KEYS := ["tough", "guard", "scrap"]
const LABELS := {"tough": "MAX HEALTH", "guard": "DODGE WINDOW", "scrap": "SCRAP BONUS"}
const MAX_LV := 3
const PRICES := [120, 300, 600]

static var _lv := {}
static var _loaded := false


static func level(key: String) -> int:
	_ensure()
	return int(_lv.get(key, 0))


static func price(key: String) -> int:
	var l := level(key)
	if l >= MAX_LV:
		return -1
	return PRICES[l]


static func buy(key: String) -> bool:
	var p := price(key)
	if p < 0 or not Wallet.spend(p):
		return false
	_lv[key] = level(key) + 1
	_save()
	return true


# +1 max hp per level
static func hp_bonus() -> int:
	return level("tough")


# longer i-frames after a hit
static func guard_mult() -> float:
	return 1.0 + 0.2 * level("guard")


# more scrap per kill
static func scrap_mult() -> float:
	return 1.0 + 0.25 * level("scrap")


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	if not Progress.save_enabled:
		return
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		for k in KEYS:
			_lv[k] = maxi(0, int(cfg.get_value("up", k, 0)))


static func _save() -> void:
	if not Progress.save_enabled:
		return
	var cfg := ConfigFile.new()
	for k in KEYS:
		cfg.set_value("up", k, int(_lv.get(k, 0)))
	cfg.save(SAVE_PATH)
