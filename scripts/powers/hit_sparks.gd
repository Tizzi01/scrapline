class_name HitSparks
extends Node
# when a power knocks a part off an enemy, sparks burst out in that power's color

const SPARK_WINDOW := 1.5   # seconds after a power fires that its hits count as power hits

var _last_color := Color.WHITE
var _last_time := -100.0
var _hooked := false


func _ready() -> void:
	for c in get_parent().get_children():
		if c is Power:
			c.activated.connect(_on_power.bind(c.name))


func _on_power(power_name: String) -> void:
	_last_color = PowerFlash.COLORS.get(power_name, Color.WHITE)
	_last_color.a = 1.0
	_last_time = Time.get_ticks_msec() / 1000.0


func _process(_d: float) -> void:
	if _hooked:
		return
	var scene := Power.scene_of(self)
	if scene == null or scene.get("boot_done") != true:
		return
	var spawner := scene.get_node_or_null("Dummies") as DummySpawner
	if spawner == null:
		return
	_hooked = true
	for c in spawner.get_children():
		_hook(c)
	spawner.child_entered_tree.connect(_hook)


func _hook(n: Node) -> void:
	if n is CyborgDummy:
		var d := n as CyborgDummy
		d.part_cut.connect(_on_part_cut.bind(d))


func _on_part_cut(_part: String, d: CyborgDummy) -> void:
	# only color the sparks for hits that came from a power, not normal slashes
	if Time.get_ticks_msec() / 1000.0 - _last_time > SPARK_WINDOW:
		return
	if not is_instance_valid(d):
		return
	_burst(d.global_position + Vector3.UP * 1.0, _last_color)


func _burst(pos: Vector3, col: Color) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = Power.fx_amount(16)
	p.lifetime = 0.35
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 120.0
	p.gravity = Vector3(0, -9, 0)
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.scale_amount_min = 0.03
	p.scale_amount_max = 0.07
	p.color = col
	Power.scene_of(self).add_child(p)
	p.global_position = pos
	get_tree().create_timer(0.7, true, false, true).timeout.connect(p.queue_free)
