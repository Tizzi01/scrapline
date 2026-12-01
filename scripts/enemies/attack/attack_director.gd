class_name AttackDirector
extends Node

@export var settings: AttackSettings
@export var enabled := true
@export var player_path: NodePath = ^"../Player"
@export var spawner_path: NodePath = ^"../Dummies"

const HEART_ON := Color(0.93, 0.27, 0.22)
const HEART_OFF := Color(0.18, 0.15, 0.13, 0.8)

var player: Player
var health: HingeHealth
var bar: HBoxContainer
var _attackers: Array = []


func _ready() -> void:
	# tests load main inside their own scene
	if not enabled or get_tree().current_scene != get_parent():
		return
	if settings == null:
		settings = AttackSettings.new()

	player = get_node(player_path) as Player
	var spawner := get_node(spawner_path)

	health = HingeHealth.new()
	health.name = "HingeHealth"
	health.settings = settings
	player.add_child(health)

	_build_bar()
	health.changed.connect(_on_hp)

	spawner.spawned.connect(_arm_robot)
	for r in get_tree().get_nodes_in_group("enemy"):
		_arm_robot(r)


func _arm_robot(r: Node) -> void:
	if not (r is CyborgDummy) or r.has_node("RobotAttack"):
		return

	var a := RobotAttack.new()
	a.name = "RobotAttack"
	a.settings = settings
	a.player = player
	a.health = health
	a.director = self
	r.add_child(a)


func _build_bar() -> void:
	var in_hud := get_tree().current_scene.get_node_or_null("HUD/Combat/Hearts") as HBoxContainer
	if in_hud != null:
		bar = in_hud
		return

	var layer := CanvasLayer.new()
	add_child(layer)

	bar = HBoxContainer.new()
	bar.position = Vector2(16, 56)
	bar.add_theme_constant_override("separation", 6)
	layer.add_child(bar)

	for i in settings.max_hp:
		var c := ColorRect.new()
		c.custom_minimum_size = Vector2(22, 22)
		c.color = HEART_ON
		bar.add_child(c)


func try_attack(r: RobotAttack) -> bool:
	_attackers = _attackers.filter(func(x): return is_instance_valid(x) and x.robot != null and x.robot.alive and x.state in [RobotAttack.State.WINDUP, RobotAttack.State.SWING])
	if r in _attackers:
		return true
	if _attackers.size() >= settings.max_attackers:
		return false
	_attackers.append(r)
	return true


func _on_hp(hp: int, _max_hp: int) -> void:
	for i in bar.get_child_count():
		(bar.get_child(i) as ColorRect).color = HEART_ON if i < hp else HEART_OFF
