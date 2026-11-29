class_name Player
extends CharacterBody3D
## MOVEMENT ONLY. The player is a floating CharacterBody3D with a cylinder shape that starts 5 cm.
## Above the floor, and its height is locked. So every contact is a wall: it slides along props and.
## Can never step or climb onto anything (the old "walked over boxes" bug can't happen).
## The look lives in ModelPivot (player_visual.gd) and the swappable `model_scene`.

@export var tuning: MoveTuning
@export var model_scene: PackedScene      ## Swap this for the real robot-ninja-cyborg model.
@export var stick_path: NodePath          ## Optional FloatStick (phone joystick).

var stick: FloatStick
var ground_y := 0.0
var use_override := false                  ## Tests / bots can drive the player.
var override_input := Vector2.ZERO
var move_input := Vector2.ZERO             ## The input used this tick (x right, y down the screen).
var facing := 0.0                          ## Yaw in radians (0 = facing up the screen, -Z).
var dash_to := Vector3.INF                 ## ONE FINGER dash: Slasher sets the next point on the line.
var stunned := false                       ## The blade bounced off junk: no movement input (Slasher sets it).
const MASK_NORMAL := 1 | 4                 ## Props and walls, and enemies (layer 3) block the player.
const MASK_DASH := 1                       ## A dash goes through enemies (it cuts them).
@export var max_dash_speed := 45.0         ## ONE FINGER: never faster than this (m/s), even if the line jumps ahead.

@onready var pivot: PlayerVisual = $ModelPivot


func _ready() -> void:
	ensure_actions()
	if tuning == null:
		tuning = MoveTuning.new()
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_mask = MASK_NORMAL
	wall_min_slide_angle = deg_to_rad(5.0)
	ground_y = position.y
	if stick == null and not stick_path.is_empty():
		stick = get_node_or_null(stick_path) as FloatStick
	if model_scene != null and pivot.get_child_count() == 0:
		pivot.set_model(model_scene.instantiate() as Node3D)


## WASD and arrows, added at runtime so project.godot stays readable.
static func ensure_actions() -> void:
	var map := {
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN]}
	for action in map:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		for k in map[action]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)


func read_input() -> Vector2:
	if use_override:
		return override_input.limit_length(1.0)
	if stick != null and stick.active():
		return stick.output
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


func _physics_process(delta: float) -> void:
	if dash_to != Vector3.INF:
		_dash(delta)
		return
	move_input = Vector2.ZERO if stunned else read_input()
	var target := Vector3(move_input.x, 0.0, move_input.y) * tuning.speed
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var k: float
	if move_input.length() > 0.01:
		k = log(10.0) / maxf(0.01, tuning.accel_time)
		if flat.dot(target) < 0.0:
			k *= tuning.turn_grip
	else:
		k = log(10.0) / maxf(0.01, tuning.stop_time)
	flat = flat.lerp(target, 1.0 - exp(-k * delta))
	velocity = flat
	move_and_slide()
	_push_props()
	# Height lock: never up, never down.
	if absf(position.y - ground_y) > 0.0001:
		position.y = ground_y
	velocity.y = 0.0
	if move_input.length() > 0.1:
		var want := atan2(-move_input.x, -move_input.y)
		facing = lerp_angle(facing, want, 1.0 - exp(-tuning.turn_rate * delta))


## ONE FINGER: go straight to the next point on the drawn line (props still block, slide along).
func _dash(delta: float) -> void:
	move_input = Vector2.ZERO
	var to := dash_to - position
	to.y = 0.0
	velocity = (to / maxf(delta, 1e-4)).limit_length(max_dash_speed)
	move_and_slide()
	if absf(position.y - ground_y) > 0.0001:
		position.y = ground_y
	# Keep a normal running speed for the run animation (and no slide when the dash ends).
	velocity = to.normalized() * tuning.speed if to.length() > 0.01 else Vector3.ZERO
	if to.length() > 0.05:
		facing = atan2(-to.x, -to.z)


func _push_props() -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var rb := c.get_collider() as RigidBody3D
		if rb == null:
			continue
		var n := c.get_normal()
		n.y = 0.0
		if n.length_squared() < 0.0001:
			continue
		var push := -n.normalized() * tuning.push_strength * rb.mass * get_physics_process_delta_time()
		rb.apply_central_impulse(push)


func speed_ratio() -> float:
	return Vector2(velocity.x, velocity.z).length() / maxf(0.01, tuning.speed)


## Move without interpolation glitches (tests, respawn).
func teleport(p: Vector3) -> void:
	position = p
	ground_y = p.y
	velocity = Vector3.ZERO
	reset_physics_interpolation()
