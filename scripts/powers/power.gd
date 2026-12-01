class_name Power
extends Node
# base for all the powers

signal activated
signal refused   # nothing to hit, cooldown kept

@export var label: String = "POWER"
@export var description: String = ""
@export var max_note: String = ""
@export var sound: AudioStream
@export var cooldown_time: float = 5.0
@export var key: int = 1   # 10 is the 0 key
@export var enabled := true

static var overdrive := false
static var free_cooldowns := false   # C key in the sandbox

var _cd := 0.0
var btn: Control = null   # PowerBar sets this
var uses := 0


static func watch_kills(spawner: DummySpawner, on_kill: Callable) -> void:
	for c in spawner.get_children():
		_watch_one(c, on_kill)
	# godot treats _watch_one.bind(x) from two callers as the same connection and refuses the 2nd
	spawner.child_entered_tree.connect(func(n: Node) -> void: _watch_one(n, on_kill))


static func _watch_one(n: Node, on_kill: Callable) -> void:
	if not on_kill.is_valid():
		return
	if n is CyborgDummy and not (n as CyborgDummy).destroyed.is_connected(on_kill):
		(n as CyborgDummy).destroyed.connect(on_kill)


# same quality tier the goo uses
static func fx_amount(base: int) -> int:
	var k: float = [0.4, 0.7, 1.0][clampi(Quality.tier, 0, 2)]
	return maxi(4, roundi(base * k))


# under the buttons, still shows in P photo mode
static func fx_layer(n: Node) -> CanvasLayer:
	return scene_of(n).get_node_or_null("HUD/Fx") as CanvasLayer


# main2 may sit inside another scene (tests)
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


func _play_sound() -> void:
	Power.play_once(self, sound)


static func play_once(owner_node: Node, stream: AudioStream) -> void:
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	owner_node.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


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
