class_name RobotAttack
extends Node
# Makes a junk robot chase Hinge and swing at him.
# Lives as a child of a CyborgDummy, the AttackDirector adds it.

enum State { IDLE, CHASE, WINDUP, SWING, RECOVER }

var settings: AttackSettings
var player: Player
var health: HingeHealth
var director: AttackDirector

var robot: CyborgDummy
var state := State.IDLE
var timer := 0.0
var cooldown := 0.0
var hit_done := false
var tell_light: OmniLight3D
var circle_sign := 1.0


func _ready() -> void:
	robot = get_parent() as CyborgDummy
	robot.walking = false
	circle_sign = 1.0 if randf() < 0.5 else -1.0   # Which way it circles while waiting.

	# Red glow on the head, this is the "watch out" tell.
	tell_light = OmniLight3D.new()
	tell_light.light_color = Color(1.0, 0.25, 0.15)
	tell_light.omni_range = 2.2
	tell_light.light_energy = 0.0
	tell_light.position = Vector3(0, 1.4, 0)
	robot.add_child(tell_light)


func _physics_process(delta: float) -> void:
	if robot == null or not robot.alive or player == null:
		return

	cooldown = maxf(0.0, cooldown - delta)
	timer += delta

	var to := player.global_position - robot.global_position
	to.y = 0.0
	var dist := to.length()

	match state:
		State.IDLE:
			_idle(dist)
		State.CHASE:
			_chase(delta, to, dist)
		State.WINDUP:
			_windup(delta, to)
		State.SWING:
			_swing(to, dist)
		State.RECOVER:
			_recover()


func _go(next: State) -> void:
	state = next
	timer = 0.0




# Just chilling until Hinge gets close.
func _idle(dist: float) -> void:
	if dist < settings.notice_range and health.alive:
		_go(State.CHASE)


# Walk at Hinge, stop when close enough to swing.
func _chase(delta: float, to: Vector3, dist: float) -> void:
	if dist > settings.notice_range * 1.3 or not health.alive:
		robot.velocity = Vector3.ZERO
		_go(State.IDLE)
		return

	_face(delta, to, 8.0)

	var close := dist <= settings.attack_range
	var my_turn := close and cooldown <= 0.0 and (director == null or director.try_attack(self))
	if my_turn:
		robot.velocity = Vector3.ZERO
		_go(State.WINDUP)
		return

	# Do not stack on the other robots, nudge away from anyone too close.
	var push := Vector3.ZERO
	for o in get_tree().get_nodes_in_group("enemy"):
		if o == robot or not (o is Node3D):
			continue
		var away := robot.global_position - (o as Node3D).global_position
		away.y = 0.0
		var d := away.length()
		if d > 0.01 and d < 1.5:
			push += away / d * (1.5 - d)

	# Walk in, or if its not my turn yet, circle around him.
	var dir := to.normalized()
	if close:
		dir = Vector3(-dir.z, 0.0, dir.x) * circle_sign * 0.5
	robot.velocity = dir * settings.chase_speed + push * 3.0
	robot.move_and_slide()
	robot.position.y = 0.0

	# Little bounce so it looks like walking.
	robot.model.position.y = absf(sin(Time.get_ticks_msec() * 0.012)) * 0.06


# The tell: leans back, arm goes up, head glows red.
func _windup(delta: float, to: Vector3) -> void:
	_face(delta, to, 4.0)

	var t := clampf(timer / settings.windup_time, 0.0, 1.0)
	tell_light.light_energy = t * 3.0
	_lean(-0.35 * t)            # Lean back.
	_arm(1.3 * t, 0.0)          # Arm goes up.

	# Shake right before it swings so you know its coming.
	if t > 0.75:
		robot.model.position.x = sin(timer * 90.0) * 0.03

	if timer >= settings.windup_time:
		robot.model.position.x = 0.0
		hit_done = false
		_go(State.SWING)


# The actual hit, arm slams forward and down.
func _swing(to: Vector3, dist: float) -> void:
	var t := clampf(timer / settings.swing_time, 0.0, 1.0)
	_lean(0.45 * t)                         # Lean into it.
	_arm(1.3 - 1.7 * t, -1.2 * t)           # Arm slams down in front.
	tell_light.light_energy = 3.0 * (1.0 - t)

	# Hit lands halfway through the swing.
	if not hit_done and t >= 0.5:
		hit_done = true
		var in_front := to.normalized().dot(_forward()) > 0.3
		var dodging := player.dash_to != Vector3.INF
		if dist <= settings.attack_range + 0.35 and in_front and not dodging:
			health.take_hit(settings.damage, to.normalized())

	if timer >= settings.swing_time:
		_go(State.RECOVER)


# Open window, this is when you punish it.
func _recover() -> void:
	var t := clampf(timer / settings.recover_time, 0.0, 1.0)
	_lean(0.45 * (1.0 - t))
	_arm(-0.4 * (1.0 - t), -1.2 * (1.0 - t))
	tell_light.light_energy = 0.0

	if timer >= settings.recover_time:
		cooldown = settings.cooldown
		_go(State.CHASE)


# Turn the robot toward Hinge.
func _face(delta: float, to: Vector3, speed: float) -> void:
	if to.length() < 0.05:
		return
	var want := atan2(to.x, to.z)
	robot.rotation.y = lerp_angle(robot.rotation.y, want, 1.0 - exp(-speed * delta))


func _forward() -> Vector3:
	return Vector3(sin(robot.rotation.y), 0.0, cos(robot.rotation.y))


# Tilt the torso (the robot's wobble spring takes it from here).
func _lean(x: float) -> void:
	robot._wobble = Vector2(x, 0.0)
	robot._wobble_v = Vector2.ZERO


# Right arm angles, skip if it got cut off.
func _arm(up: float, fwd: float) -> void:
	var arm: Dictionary = robot.parts.get("arm_r", {})
	if arm.get("attached", false):
		var n := arm["node"] as Node3D
		n.rotation = Vector3(0.0, fwd, up)
