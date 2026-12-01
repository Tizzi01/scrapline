class_name Power
extends Node

signal activated
signal refused   # nothing to hit, cooldown kept

@export var label: String = "POWER"
@export var description: String = ""
@export var cooldown_time: float = 5.0
@export var key: int = 1   # 10 is the 0 key

static var overdrive := false
static var free_cooldowns := false   # C key in the sandbox

var _cd := 0.0
var btn: Control = null   # PowerBar sets this


# same quality tier the goo uses
static func fx_amount(base: int) -> int:
	var k: float = [0.4, 0.7, 1.0][clampi(Quality.tier, 0, 2)]
	return maxi(4, roundi(base * k))


# main2 may sit inside another scene (tests)
static func scene_of(n: Node) -> Node:
	return n.owner if n.owner != null else n.get_tree().current_scene


func can_use() -> bool:
	return overdrive or free_cooldowns or _cd <= 0.0


func use(ctx: Dictionary) -> void:
	if not can_use():
		return
	if not has_target(ctx):
		refused.emit()
		return
	if not overdrive and not free_cooldowns:
		_cd = cooldown_time
	_activate(ctx)
	activated.emit()


func _activate(_ctx: Dictionary) -> void:
	pass


func on_maxed() -> void:
	pass


func has_target(_ctx: Dictionary) -> bool:
	return true


func enemy_within(ctx: Dictionary, reach: float) -> bool:
	var player := ctx.get("player") as Node3D
	var spawner := ctx.get("spawner") as DummySpawner
	if player == null or spawner == null:
		return false
	for e in spawner.all():
		var flat := e.global_position - player.global_position
		flat.y = 0.0
		if flat.length() <= reach:
			return true
	return false


func reduce_cooldown(frac: float) -> void:
	_cd = maxf(0.0, _cd * (1.0 - frac))


func reset_cooldown() -> void:
	_cd = 0.0


func cd_frac() -> float:
	return _cd / cooldown_time if cooldown_time > 0.0 else 0.0


func _process(delta: float) -> void:
	if _cd > 0.0:
		_cd = maxf(0.0, _cd - delta)
