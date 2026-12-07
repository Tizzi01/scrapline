extends Power
class_name GravityPower
# crushes every robot near you flat for a bit

@export var reach := 7.0
@export var hold := 2.5

var _held: Array[Node] = []


func _ready() -> void:
	label = "GRAVITY"
	description = "slam every robot near you into the floor and hold them there"
	max_note = "they stay down a second longer"
	cooldown_time = 10.0
	key = 9


func on_maxed() -> void:
	hold += 1.0


func has_target(ctx: Dictionary) -> bool:
	return enemy_within(ctx, reach)


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Node3D
	var spawner := ctx.get("spawner") as DummySpawner
	if player == null or spawner == null: return
	var at := player.global_position
	Power.burst_ring(self, at, reach, Color(0.25, 0.05, 0.4), 0.4)
	Sfx.play_at(self, "power_slam", at)
	for e in spawner.all():
		if not e.alive: continue
		var flat := e.global_position - at
		flat.y = 0.0
		if flat.length() > reach: continue
		e.process_mode = Node.PROCESS_MODE_DISABLED
		create_tween().tween_property(e.model, "scale", Vector3(1.3, 0.35, 1.3), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_held.append(e)
	var juice := ctx.get("juice") as Juice
	if juice != null: juice.shake(0.5, 0.4)
	get_tree().create_timer(hold, true, false, true).timeout.connect(_release)


func _release() -> void:
	for e in _held:
		if not is_instance_valid(e): continue
		e.process_mode = Node.PROCESS_MODE_INHERIT
		create_tween().tween_property(e.model, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_held.clear()
