class_name Power
extends Node
# base for all sandbox powers: cooldown, activate, hud button ref

signal activated
signal refused   # pressed while ready, but there was nothing to hit (cooldown kept)

@export var label: String = "POWER"
@export var description: String = ""   # one plain line for the help panel
@export var cooldown_time: float = 5.0
@export var key: int = 1   # maps to keyboard 1-9, 10 maps to 0

static var overdrive := false        # while true every power skips its cooldown (overdrive meter)
static var free_cooldowns := false   # same, but toggled by hand in the sandbox (C key)

var _cd := 0.0
var btn: Control = null   # set by PowerBar after hud is built


# particle count for power effects: fewer on weaker phones, same LOW / MED / HIGH tier the goo uses
static func fx_amount(base: int) -> int:
	var k: float = [0.4, 0.7, 1.0][clampi(Quality.tier, 0, 2)]
	return maxi(4, roundi(base * k))


# the scene these nodes were saved in (main2), so lookups like "HUD" or "Dummies" still work
# when main2 is placed inside another scene, like the tests do. Falls back to the current scene.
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


# override in subclass
func _activate(_ctx: Dictionary) -> void:
	pass


# override to give the power a bonus when PowerLevels maxes it out
func on_maxed() -> void:
	pass


# override for powers that need an enemy in range; when false, use() does nothing and keeps the cooldown
func has_target(_ctx: Dictionary) -> bool:
	return true


# shared helper: is any living enemy within `reach` metres of the player (flat distance)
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
