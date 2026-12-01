class_name Power
extends Node

signal activated

@export var label: String = "POWER"
@export var cooldown_time: float = 5.0
@export var key: int = 1

static var overdrive := false

var _cd := 0.0
var btn: Control = null   # PowerBar sets this


func can_use() -> bool:
	return overdrive or _cd <= 0.0


func use(ctx: Dictionary) -> void:
	if not can_use():
		return
	if not overdrive:
		_cd = cooldown_time
	_activate(ctx)
	activated.emit()


func _activate(_ctx: Dictionary) -> void:
	pass


func reduce_cooldown(frac: float) -> void:
	_cd = maxf(0.0, _cd * (1.0 - frac))


func reset_cooldown() -> void:
	_cd = 0.0


func cd_frac() -> float:
	return _cd / cooldown_time if cooldown_time > 0.0 else 0.0


func _process(delta: float) -> void:
	if _cd > 0.0:
		_cd = maxf(0.0, _cd - delta)
