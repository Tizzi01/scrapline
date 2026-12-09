class_name Player
extends CharacterBody3D
# movement only, floating body with the height locked so every contact is a wall

@export var tuning: MoveTuning
@export var model_scene: PackedScene
@export var stick_path: NodePath

var stick: FloatStick
var ground_y := 0.0
var use_override := false   # tests and bots drive it
var override_input := Vector2.ZERO
var move_input := Vector2.ZERO
var facing := 0.0   # yaw, 0 = up the screen
var dash_to := Vector3.INF
var stunned := false
const MASK_NORMAL := 1 | 4   # props, walls, enemies
const MASK_DASH := 1   # dash goes through enemies
@export var max_dash_speed := 45.0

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

	var have := pivot.model.scene_file_path if pivot.model != null else ""
	if model_scene != null and have != model_scene.resource_path:
		pivot.set_model(model_scene.instantiate() as Node3D)
	pivot.model.call("go_weapon", 0 if Loadout.fists() else maxi(Loadout.picked, 1))

var _swipe_from := Vector2.INF

var _tap_from := Vector2.ZERO
var _shot_ms := 0

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_Q:
		_switch_weapon(1)
	elif ev is InputEventScreenTouch:
		_tap(ev.pressed, ev.position)
		if ev.pressed:
			_swipe_from = ev.position if ev.position.y < get_viewport().get_visible_rect().size.y * 0.16 else Vector2.INF
		elif _swipe_from != Vector2.INF:
			var dx: float = ev.position.x - _swipe_from.x
			_swipe_from = Vector2.INF
			if absf(dx) > 80.0:
				_switch_weapon(1 if dx > 0.0 else -1)
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_tap(ev.pressed, ev.position)
	elif ev is InputEventMouseMotion or ev is InputEventScreenDrag:
		_look(ev.position)

func _switch_weapon(d: int) -> void:
	var i := Loadout.picked
	for n in Loadout.WEAPONS.size():
		i = wrapi(i + d, 0, Loadout.WEAPONS.size())
		if Loadout.owned(i):
			break
	Loadout.pick(i)
	pivot.model.call("go_weapon", i)


func _tap(pressed: bool, pos: Vector2) -> void:
	if pressed:
		_tap_from = pos
		_look(pos)
	elif Loadout.picked == 3 and pos.distance_to(_tap_from) < 24.0:
		_shoot(pos)


func _shoot(p: Vector2) -> void:
	var now := Time.get_ticks_msec()
	if now - _shot_ms < 80:
		return
	_shot_ms = now
	var at := _aim_point(p)
	if at == Vector3.INF:
		return
	var from: Vector3 = pivot.model.call("muzzle")
	var b := Bullet.new()
	b.dir = (at - from).normalized()
	var sp := get_node_or_null("../Dummies")
	b.targets = sp.all() if sp != null else get_tree().get_nodes_in_group("enemy")
	get_parent().add_child(b)
	b.global_position = from + b.dir * 0.5
	facing = atan2(-b.dir.x, -b.dir.z)


func _aim_point(p: Vector2) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector3.INF
	var o := cam.project_ray_origin(p)
	var n := cam.project_ray_normal(p)
	if absf(n.y) < 0.001:
		return Vector3.INF
	return o + n * ((0.8 - o.y) / n.y)


func _look(p: Vector2) -> void:
	if Loadout.picked != 3:
		return
	var a := _aim_point(p)
	if a != Vector3.INF:
		pivot.model.call("aim_at", a)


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
	_footsteps(delta)

	if absf(position.y - ground_y) > 0.0001:
		position.y = ground_y
	velocity.y = 0.0

	if move_input.length() > 0.1:
		var want := atan2(-move_input.x, -move_input.y)
		facing = lerp_angle(facing, want, 1.0 - exp(-tuning.turn_rate * delta))


const STEP_LEN := 1.3   # about 4 steps a second at full run
var _stride := STEP_LEN * 0.5
var _last_step_pos := Vector3.INF


func _footsteps(delta: float) -> void:
	var p := global_position
	if _last_step_pos == Vector3.INF:
		_last_step_pos = p
		return
	var moved := Vector2(p.x - _last_step_pos.x, p.z - _last_step_pos.z).length()
	_last_step_pos = p
	if moved > 2.0:   # teleport
		return
	if moved / maxf(delta, 1e-4) < 0.6:
		_stride = STEP_LEN * 0.5
		return
	_stride += moved
	if _stride >= STEP_LEN:
		_stride -= STEP_LEN
		Sfx.play_at(self, "footstep", p + Vector3.UP * 0.1, 0.1)


func _dash(delta: float) -> void:
	move_input = Vector2.ZERO
	var to := dash_to - position
	to.y = 0.0
	velocity = (to / maxf(delta, 1e-4)).limit_length(max_dash_speed)
	move_and_slide()
	if absf(position.y - ground_y) > 0.0001:
		position.y = ground_y
	_footsteps(delta)

	# normal run speed for the anim, no slide when it ends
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


func teleport(p: Vector3) -> void:
	_last_step_pos = Vector3.INF
	position = p
	ground_y = p.y
	velocity = Vector3.ZERO
	reset_physics_interpolation()
