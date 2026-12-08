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
@export var cast_kick := true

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


static func puff() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	p.mesh = bm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.material_override = m
	p.local_coords = true   # global mode draws it in the wrong spot
	return p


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
	cast_feel(ctx)
	_activate(ctx)
	activated.emit()


func cast_feel(ctx: Dictionary) -> void:
	if not cast_kick:
		return
	var juice := ctx.get("juice") as Juice
	if juice != null:
		juice.slowmo(0.5, 0.1)
		juice.shake(0.1, 0.15)

	var player := ctx.get("player") as Node3D
	if player != null:
		var pivot := player.get_node_or_null("ModelPivot") as Node3D
		if pivot != null:
			var tw := create_tween().set_ignore_time_scale(true)
			tw.tween_property(pivot, "scale", Vector3(0.82, 1.22, 0.82), 0.06)
			tw.tween_property(pivot, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if btn != null and is_instance_valid(btn):
		btn.pivot_offset = btn.size * 0.5
		var bt := create_tween().set_ignore_time_scale(true)
		bt.tween_property(btn, "scale", Vector2(1.18, 1.18), 0.05)
		bt.tween_property(btn, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _play_sound() -> void:
	if sound != null:
		Power.play_once(self, sound)
	else:
		Sfx.play(self, "power_" + label.to_lower(), 0.03)


static func play_once(owner_node: Node, stream: AudioStream, fallback := "") -> void:
	if stream == null:
		if fallback != "":
			Sfx.play(owner_node, fallback, 0.03)
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	owner_node.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


# reach ring
static func burst_ring(owner_node: Node, origin: Vector3, reach: float, col: Color, time := 0.3) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 48   # 48 or it looks like a hexagon
	torus.ring_segments = 6

	var mi := MeshInstance3D.new()
	mi.name = "BurstRing"
	mi.mesh = torus
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, 0.9)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat

	scene_of(owner_node).add_child(mi)
	mi.global_position = origin + Vector3.UP * 0.06
	mi.scale = Vector3(0.3, 0.3, 0.3)

	var tw := owner_node.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(reach, 0.4, reach), time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, time + 0.12).set_delay(0.1)
	tw.chain().tween_callback(mi.queue_free)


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
