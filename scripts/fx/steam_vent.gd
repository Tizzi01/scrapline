class_name SteamVent
extends Node3D

signal blasted(at: Vector3)

enum State { IDLE, WARN, BLAST }

@export var every := 4.0
@export var warn_time := 1.0
@export var blast_time := 0.7
@export var lift := 7.0
@export var hover := 1.15         # 1 = cancels gravity
@export var shove := 3.0
@export var damage := 0           # hearts, 0 = just a shove
@export var start_offset := -1.0  # below 0 = random

var state := State.IDLE
var _t := 0.0
var _hit := {}   # who already got shoved this blast

@onready var _area: Area3D = $Blast
@onready var _steam: CPUParticles3D = $Steam
@onready var _puffs: CPUParticles3D = $Puffs
@onready var _light: OmniLight3D = $Light


func _ready() -> void:
	_t = start_offset if start_offset >= 0.0 else randf() * every
	_steam.emitting = false
	_puffs.emitting = false
	_light.light_energy = 0.0


func _physics_process(delta: float) -> void:
	_t += delta

	match state:
		State.IDLE:
			if _t >= every:
				_go(State.WARN)
		State.WARN:
			_light.light_energy = lerpf(0.0, 1.5, _t / warn_time)
			if _t >= warn_time:
				_go(State.BLAST)
		State.BLAST:
			_push_all(delta)
			if _t >= blast_time:
				_go(State.IDLE)


func _go(next: State) -> void:
	state = next
	_t = 0.0

	_puffs.emitting = next == State.WARN
	_steam.emitting = next == State.BLAST

	if next == State.BLAST:
		_hit.clear()
		_light.light_energy = 2.5
		Sfx.play_at(self, "vent_blast", global_position + Vector3.UP * 0.5, 0.04)
		blasted.emit(global_position)
	elif next == State.WARN:
		Sfx.play_at(self, "vent_warn", global_position + Vector3.UP * 0.5, 0.04)
	elif next == State.IDLE:
		_light.light_energy = 0.0


func fire() -> void:
	_go(State.BLAST)


# the gauge reads this
func warn_progress() -> float:
	if state != State.WARN:
		return 0.0
	return clampf(_t / warn_time, 0.0, 1.0)


func _push_all(delta: float) -> void:
	for body in _area.get_overlapping_bodies():
		if body is RigidBody3D:
			_lift_bit(body)
		elif body is CharacterBody3D:
			_shove(body, delta)


func _lift_bit(b: RigidBody3D) -> void:
	if not _hit.has(b):
		_hit[b] = true
		b.apply_central_impulse(Vector3.UP * lift * b.mass)

	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	b.apply_central_force(Vector3.UP * g * hover * b.mass * b.gravity_scale)
	b.sleeping = false


func _shove(body: CharacterBody3D, delta: float) -> void:
	var dir := out_dir(body.global_position)

	var health := body.get_node_or_null("HingeHealth") as HingeHealth
	if health != null:
		if _hit.has(body):
			return
		_hit[body] = true
		if damage > 0:
			health.take_hit(damage, dir)
		else:
			health.knock = dir * shove / 0.15
			health.knock_t = 0.15
		return

	body.move_and_collide(dir * shove / blast_time * delta)


func out_dir(at: Vector3) -> Vector3:
	var d := at - global_position
	d.y = 0.0
	if d.length() < 0.01:
		return Vector3.FORWARD
	return d.normalized()
