class_name Power
extends Node
# base for all sandbox powers: cooldown, target check, activate, optional sound, hud button ref.
# A new power overrides _activate (and has_target / on_maxed when it needs them).
# Shared helpers for the power scripts: scene_of, watch_kills, fx_amount, enemy_within.

signal activated
signal refused   # pressed while ready, but there was nothing to hit (cooldown kept)

@export var label: String = "POWER"
@export var description: String = ""   # one plain line for the help panel
@export var max_note: String = ""      # what on_maxed() gives, shown in the help panel
@export var sound: AudioStream          # optional: drop a sound in the Inspector and it plays on use
@export var cooldown_time: float = 5.0
@export var key: int = 1   # maps to keyboard 1-9, 10 maps to 0
@export var enabled := true   # false = no button and no key (SHOW switch in the POWERS panel)

static var overdrive := false        # while true every power skips its cooldown (overdrive meter)
static var free_cooldowns := false   # same, but toggled by hand in the sandbox (C key)

var _cd := 0.0
var btn: Control = null   # set by PowerBar after hud is built
var uses := 0             # times fired this session, shown in the help panel


# calls `on_kill` every time a robot dies: the ones alive now and every one spawned later
static func watch_kills(spawner: DummySpawner, on_kill: Callable) -> void:
	for c in spawner.get_children():
		_watch_one(c, on_kill)
	# a lambda per caller: Godot treats `_watch_one.bind(x)` from different callers as the
	# same connection and refuses the second one
	spawner.child_entered_tree.connect(func(n: Node) -> void: _watch_one(n, on_kill))


static func _watch_one(n: Node, on_kill: Callable) -> void:
	if not on_kill.is_valid():
		return   # the watcher itself is gone
	if n is CyborgDummy and not (n as CyborgDummy).destroyed.is_connected(on_kill):
		(n as CyborgDummy).destroyed.connect(on_kill)


# particle count for power effects: fewer on weaker phones, same LOW / MED / HIGH tier the goo uses
static func fx_amount(base: int) -> int:
	var k: float = [0.4, 0.7, 1.0][clampi(Quality.tier, 0, 2)]
	return maxi(4, roundi(base * k))


# the HUD layer for full-screen effects (tints, flashes, the time stop grey): under the buttons and
# numbers, and still visible in P photo mode, which hides only the Controls and Combat layers
static func fx_layer(n: Node) -> CanvasLayer:
	return scene_of(n).get_node_or_null("HUD/Fx") as CanvasLayer


# the scene these nodes were saved in (main2), so lookups like "HUD" or "Dummies" still work
# when main2 is placed inside another scene, like the tests do. Falls back to the current scene.
static func scene_of(n: Node) -> Node:
	return n.owner if n.owner != null else n.get_tree().current_scene


func can_use() -> bool:
	return overdrive or free_cooldowns or _cd <= 0.0


func use(ctx: Dictionary) -> void:
	if not enabled or not can_use():
		return
	if not has_target(ctx):
		refused.emit()
		return
	if not overdrive and not free_cooldowns:
		_cd = cooldown_time
	uses += 1
	_play_sound()
	_activate(ctx)
	activated.emit()


# plays `sound` once if one is set (none yet, so powers are silent until sounds are picked)
func _play_sound() -> void:
	Power.play_once(self, sound)


# one-shot sound under `owner_node`, freed when done; does nothing for an empty slot.
# Every power system has an empty sound slot in the Inspector that goes through this.
static func play_once(owner_node: Node, stream: AudioStream) -> void:
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	owner_node.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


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
