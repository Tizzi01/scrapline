class_name BlinkPower
extends ShadowStepPower

@export var range_m := 12.0

var _target := Vector3.INF


func _ready() -> void:
	label = "BLINK"
	description = "right click a spot on the ground and you blink there"
	max_note = "blinks 4 m further"
	cooldown_time = 3.0
	key = 14


func on_maxed() -> void:
	range_m += 4.0


func has_target(_ctx: Dictionary) -> bool:
	return true


func _unhandled_input(ev: InputEvent) -> void:
	var mb := ev as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_RIGHT or not can_use(): return
	var ctx: Dictionary = get_parent().get("_ctx")
	var sl := ctx.get("slasher") as Slasher
	if sl == null: return
	_target = sl.ground(mb.position)
	use(ctx)


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Player
	if player == null: return
	var from := player.global_position
	var to := _target if _target != Vector3.INF else from + Vector3(0, 0, -4.0)
	_target = Vector3.INF
	to.y = 0.0
	var flat := to - from
	flat.y = 0.0
	if flat.length() > range_m: to = from + flat.normalized() * range_m
	_spawn_afterimages(player, afterimage_count)
	Power.burst_ring(self, from, 2.0, Color(0.24, 0.45, 1.0), 0.25)
	player.teleport(to)
	Power.burst_ring(self, to, 3.0, Color(0.24, 0.45, 1.0), 0.3)
	Sfx.play_at(self, "power_step", to + Vector3.UP * 0.8, 0.1)
	_spawn_afterimages(player, 2)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is CyborgDummy:
			e.dazed = 0.5
