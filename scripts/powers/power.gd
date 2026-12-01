class_name Power
extends Node
# base for all sandbox powers: cooldown, activate, hud button ref

signal activated

@export var label: String = "POWER"
@export var cooldown_time: float = 5.0
@export var key: int = 1   # maps to keyboard 1-9

var _cd := 0.0
var btn: Control = null   # set by PowerBar after hud is built


func can_use() -> bool:
	return _cd <= 0.0


func use(ctx: Dictionary) -> void:
	if not can_use():
		return
	_cd = cooldown_time
	_activate(ctx)
	activated.emit()


# override in subclass
func _activate(_ctx: Dictionary) -> void:
	pass


func cd_frac() -> float:
	return _cd / cooldown_time if cooldown_time > 0.0 else 0.0


func _process(delta: float) -> void:
	if _cd > 0.0:
		_cd = maxf(0.0, _cd - delta)
