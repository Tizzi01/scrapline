class_name Slasher
extends Node3D
# how it plays is in STEP2-SLASH.txt

signal cut(dummy: CyborgDummy, result: String)
signal swing_started
signal swing_ended(length: float)
signal clanged(at: Vector3, prop: Node3D, power: float)

enum { IDLE, ARMED, DRAW, SWING, DASH, RECOVER, STUN, PLAN, TRAVEL, HOME }
# plan = one finger line drawn, dash on lift. travel and home = the far cut dash out and back
enum { WIND, PATH, OVER }

@export var tuning: SlashSettings
@export var player_path: NodePath
@export var rig_path: NodePath
@export var spawner_path: NodePath
@export var blade_height := 0.95
@export var hilt := 0.45
@export var reach_near := 1.05       #for a 1.09 m blade
@export var reach_far := 1.6
@export var body_gap := 0.85
@export var clang_sound: AudioStream
@export var sweep_step := 0.1        #m, or the blade tunnels through junk
@export var low_ray_y := 0.15        #low sweep, catches a lying tyre

var settings: SlashSettings
var defaults: SlashSettings
var player: Player
var rig: CamRig
var spawner: DummySpawner
var juice: Juice
var goo: GooFx
var trail: SlashTrail
var clang: ClangFx
var ring: SwingRing
var line: StrokeLine
var path_line: MeshInstance3D
var path_im := ArrayMesh.new()
var stroke := SwingStroke.new()

var state := IDLE
var phase := WIND
var live := false
var blade := 0.0            # blade yaw, same convention as player.facing
var omega := 0.0
var stroke_len := 0.0       # metres used in this stroke, marking this sopt need to come back to it later
var recover_left := 0.0
var recover_total := 0.0

var cuts := 0
var kills := 0
var swings := 0
var bounces := 0
var shoves := 0
var last_clang := {}        # at, normal, prop, collider, f, speed, power, tip
var stun_left := 0.0
var stun_total := 0.0
var last_impact := 1.0
var last_hit_speed := 0.0

var tip := Vector3.ZERO
var tip_rel := Vector3.ZERO
var tip_tan := Vector3.ZERO
var root_off := Vector3.ZERO
var swing_s := 0.0
var _t := 0.0
var _wind_time := 0.1
var _path_time := 0.3
var _over_d := 0.1
var _wind_from := Vector3.ZERO
var _wind_h := 0.8
var _back := Vector3.BACK
var _stand := Vector3.INF   # far cut stand spot, INF = where he is
var _home := Vector3.INF
var _trip_t := 0.0
var _hop := false
var _arc_k := 1.0
var _arc_c0 := 1.0
var _arc_c3 := 0.5
var _arc_prof := PackedFloat32Array()
var _arc_bulge := 0.0
const PROF_N := 24

const LAST_RESORT_REACH := 0.3   # m, cant be reached even pulled in
const FIST_REACH := 0.45   # m, a punch stops here
var _over_time := 0.09
var _grip := 0.0
var punch := -1   # -1 sword, 0 jab, 1 hook, 2 uppercut
var _line_prev := Vector3.ZERO   # the ground line is what cuts, not the lifted tip
var _tip_prev := Vector3.ZERO
var _hilt_prev := Vector3.ZERO
var _have_prev := false
var _start_screen := Vector2.ZERO
var _start_world := Vector3.ZERO
var _now_world := Vector3.ZERO
var _finger_down := false
var _live_tip := Vector3.ZERO
var _meter_start := 0.0
var _meter_dir := 1.0

var path: PackedVector3Array = []
var path_len := 0.0
var dash_s := 0.0
var _drawing := false
var _dash_prev := Vector3.ZERO
var _dash_over := 0.0
var _drawn_s := -1.0
var _drawn_n := 0

var _stun_t := 0.0
var _bounce_from := Vector3.ZERO
var _bounce_to := Vector3.ZERO
var _bounce_h := 0.8
var _bounce_dir := Vector3.FORWARD
var _bounce_root := Vector3.ZERO


func _ready() -> void:
	process_physics_priority = 10   # after the player moved

	settings = (tuning if tuning != null else load("res://settings/slash.tres") as SlashSettings)
	settings = settings.duplicate() if settings != null else SlashSettings.new()
	defaults = settings.duplicate()

	if not player_path.is_empty():
		player = get_node_or_null(player_path) as Player
	if not rig_path.is_empty():
		rig = get_node_or_null(rig_path) as CamRig
	if not spawner_path.is_empty():
		spawner = get_node_or_null(spawner_path) as DummySpawner

	juice = _child("Juice", Juice) as Juice
	juice.rig = rig

	goo = _child("Goo", GooFx) as GooFx
	goo.settings = settings

	trail = _child("Trail", SlashTrail) as SlashTrail
	clang = _child("Clang", ClangFx) as ClangFx

	ring = _child("Ring", SwingRing) as SwingRing
	ring.set_radius(settings.ring_radius)

	line = _child("StrokeLine", StrokeLine) as StrokeLine

	path_line = _child("DashLine", MeshInstance3D) as MeshInstance3D
	path_line.top_level = true
	path_line.mesh = path_im
	path_line.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 20, 120))
	path_line.material_override = SlashTrail.material()
	path_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if spawner != null:
		spawner.goo = goo
		spawner.slash = settings


func _child(child_name: String, kind) -> Node:
	var n := get_node_or_null(child_name)
	if n == null:
		n = kind.new()
		n.name = child_name
		add_child(n)
	return n


func mode_b() -> bool:
	return settings.mode == 1


func live_style() -> bool:
	return settings.draw_style == 1


func set_mode(m: int) -> void:
	cancel()
	settings.mode = m


func set_style(s: int) -> void:
	cancel()
	settings.draw_style = s


# powers scale this, windcut a quarter turn, spells near endless
var ink_scale := 1.0


func max_len() -> float:
	return settings.max_stroke() * ink_scale


func max_rot() -> float:
	return settings.max_rotation() * ink_scale


func meter_span() -> float:
	return minf(settings.stroke_turns * TAU * ink_scale, TAU)


func fizzle(seconds: float) -> void:
	if player == null:
		return
	player.stunned = true
	clang.dizzy(player, seconds)
	var pivot := player.get_node_or_null("ModelPivot") as Node3D
	if pivot != null:
		var tw := create_tween()
		for i in 3:
			tw.tween_property(pivot, "rotation:z", deg_to_rad(7.0 if i % 2 == 0 else -7.0), seconds * 0.3)
		tw.tween_property(pivot, "rotation:z", 0.0, seconds * 0.1)
	get_tree().create_timer(seconds, false, true).timeout.connect(_unfizzle)


func _unfizzle() -> void:
	if state == STUN:
		return   # a real clang took over
	if player != null:
		player.stunned = false
	clang.stop_dizzy()


func busy() -> bool:
	return (state == SWING or state == DASH or state == ARMED or state == DRAW
			or state == STUN or state == PLAN)


func stunned() -> bool:
	return state == STUN



func press(screen: Vector2) -> void:
	if Loadout.picked == 3:
		return   # the gun shoots, no drawing
	_finger_down = true
	if state != IDLE:
		return
	if player != null and player.stunned:
		return
	_start_screen = screen
	_start_world = ground(screen)
	_now_world = _start_world

	if mode_b():
		state = ARMED
		juice.draw_slowmo = settings.draw_slowmo
		juice._apply()
		return

	var rel := _start_world - hero_pos()
	rel.y = 0.0

	var d := rel.length()
	if (settings.dash_return and not live_style() and d > settings.ring_radius
			and d <= settings.ring_radius + settings.dash_reach):
		_home = hero_pos()
		_stand = _home + rel - rel / d * settings.ring_radius * 0.5
		rel = _start_world - _stand
		rel.y = 0.0
	if not stroke.begin(rel, settings.ring_radius, max_len(), max_rot()):
		_stand = Vector3.INF
		_home = Vector3.INF
		return
	_meter_start = SwingRing.angle_of(rel)
	ring.set_alpha(settings.ring_alpha_draw)
	_update_meter()

	if live_style():
		_begin_live()
	else:
		state = DRAW
		line.set_stroke(stroke)


func drag(screen: Vector2) -> void:
	if not _finger_down:
		return
	_now_world = ground(screen)

	if state == ARMED and screen.distance_to(_start_screen) >= settings.arm_px:
		if live_style():
			_begin_dash()
		else:
			_begin_plan()
	if (state == DASH or state == PLAN) and _drawing:
		_extend_path()

	if state == DRAW or (state == SWING and live and phase == PATH):
		var rel := _now_world - hero_pos()
		rel.y = 0.0
		if stroke.add(rel):
			if state == DRAW:
				line.set_stroke(stroke)
			_update_meter()


func release(_screen: Vector2) -> void:
	_finger_down = false
	if state == ARMED:
		state = IDLE
	elif state == PLAN:
		_drawing = false
		if path_len >= settings.min_stroke:
			_launch_dash()
		else:
			_clear_path()
			_meter_off()
			state = IDLE
	elif state == DRAW:
		if stroke.length >= settings.min_stroke:
			if _stand != Vector3.INF:
				_start_trip()
			else:
				_begin_path_swing()
		else:
			_stand = Vector3.INF
			_home = Vector3.INF
			state = IDLE
			line.clear()
			_meter_off()
	elif state == SWING and live and phase == PATH:
		_finish_path()
	elif state == DASH:
		_drawing = false

	juice.draw_slowmo = 1.0
	juice._apply()


func cancel() -> void:
	_finger_down = false
	_drawing = false
	state = IDLE
	_stand = Vector3.INF
	_home = Vector3.INF
	juice.draw_slowmo = 1.0
	juice._apply()

	trail.clear()
	line.clear()
	stroke.reset()
	_meter_off()
	_clear_path()
	ring.set_ready(1.0)

	if player != null:
		player.dash_to = Vector3.INF
		player.collision_mask = Player.MASK_NORMAL
		player.stunned = false
	stun_left = 0.0
	clang.stop_dizzy()
	var sp := pose()
	if sp != null:
		sp.stagger = 0.0
	_drive(false)


func ground(screen: Vector2) -> Vector3:
	var cam := rig.cam if rig != null else get_viewport().get_camera_3d()
	if cam == null:
		return Vector3(screen.x * 0.01, 0, screen.y * 0.01)
	var o := cam.project_ray_origin(screen)
	var n := cam.project_ray_normal(screen)
	if absf(n.y) < 1e-4:
		return Vector3(o.x, 0, o.z)
	var t := -o.y / n.y
	return o + n * t


static func dir_of(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


static func yaw_of(v: Vector3) -> float:
	return atan2(-v.x, -v.z)


func blade_len() -> float:
	var m := _model()
	if m != null and "blade_len" in m:
		return float(m.get("blade_len"))
	return 1.0


func _fist_reach(hilt: Vector2, at: Vector2) -> Vector2:
	var d := at - hilt
	if d.length() > FIST_REACH:
		return hilt + d.normalized() * FIST_REACH
	return at


func hero_pos() -> Vector3:
	if _stand != Vector3.INF:
		return _stand   # far cut, the line hangs off the stand spot
	return (Vector3(player.global_position.x, 0.0, player.global_position.z)
			if player != null else Vector3.ZERO)


func _model() -> Node:
	if player == null:
		return null
	var pv := player.get_node_or_null("ModelPivot") as PlayerVisual
	return pv.model if pv != null else null


func pose() -> SwingPose:
	var m := _model()
	return m.get("swing_pose") as SwingPose if m != null and "swing_pose" in m else null


func tip_height_for(rel: Vector3) -> float:
	var k := smoothstep(0.45, 1.25, Vector2(rel.x, rel.z).length())

	var close_h := lerpf(0.55, 0.35, settings.arm_pull_in)
	return lerpf(settings.tip_height * close_h, settings.tip_height, k)


func crouch_for(rel: Vector3) -> float:
	var d := Vector2(rel.x, rel.z).length()
	var near := 1.0 - smoothstep(0.45, 1.25, d)
	var far := smoothstep(reach_far, maxf(reach_far + 0.1, settings.ring_radius), d)
	return settings.crouch * maxf(near, far * 0.7)


func root_offset_for(rel: Vector3) -> Vector3:
	var k := blade_len() / 1.09  # 1.09 = the blade it was tuned on
	var near := reach_near * k
	var far := reach_far * k
	var flat := _lifted_flat(rel)
	var d := flat.length()

	var off := Vector3.ZERO

	if d < near:
		var back := minf(settings.step_back, near - d)
		back = maxf(back, LAST_RESORT_REACH - d)   # tip inside his body, has to give
		off += _back * back

	if d > far:
		off += flat.normalized() * minf(settings.lunge, d - far)
	return off


func _lifted_flat(rel: Vector3) -> Vector3:
	var g := hero_pos() + Vector3(rel.x, 0.0, rel.z)
	var p := view_lift(g, tip_height_for(rel))
	return Vector3(p.x - hero_pos().x, 0.0, p.z - hero_pos().z)


# mean: average instead of the biggest move, keeps zigzags in reach
func _window_offset(s0: float, s1: float, mean := false) -> Vector3:
	s0 = maxf(s0, 0.0)
	var best := root_offset_for(stroke.at(s0))
	var sum := best
	var n := 1

	var s := s0 + 0.15
	while s < s1 and s < stroke.length + 0.15:
		var o := root_offset_for(stroke.at(s))
		sum += o
		n += 1
		if o.length() > best.length():
			best = o
		s += 0.15
	return sum / n if mean else best


func _fit_offset(off: Vector3, rel: Vector3) -> Vector3:
	var k := blade_len() / 1.09
	rel = _lifted_flat(rel)
	var v := Vector3(rel.x - off.x, 0.0, rel.z - off.z)
	var d := v.length()
	if d < 1e-3:
		return off

	if d > reach_far * k:
		off += v / d * (d - reach_far * k)

	elif d < reach_near * k:
		var away := minf(reach_near * k - d, settings.step_back)
		away = maxf(away, LAST_RESORT_REACH - d)
		if away > 0.0:
			off -= v / d * away

	var limit := maxf(settings.lunge, maxf(settings.step_back, LAST_RESORT_REACH))
	return off.limit_length(limit)


func _clear_of_enemies(h: Vector3, off: Vector3) -> Vector3:
	for d in _targets():
		var v := Vector3(h.x + off.x - d.global_position.x, 0.0, h.z + off.z - d.global_position.z)
		var dist := v.length()
		if dist < body_gap:
			var away := (v / dist if dist > 1e-3
					else -Vector3(tip_rel.x, 0, tip_rel.z).normalized())
			off += away * (body_gap - dist)
	return off


func _ease(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	var uk := pow(u, 1.0 + 0.35 * settings.swing_ease)   # fastest bit lands ~60% in
	var smoother := uk * uk * uk * (uk * (uk * 6.0 - 15.0) + 10.0)
	return lerpf(u, smoother, settings.swing_ease)


func _arc_h(u: float, rel: Vector3) -> float:
	var flat_d := Vector2(rel.x, rel.z).length()
	var a := settings.blade_arc * _arc_k * smoothstep(0.45, 1.2, flat_d)

	# cubic bezier
	var v := 1.0 - u
	var c := v * v * v * _arc_c0
	c += 3.0 * u * v * v * -0.8
	c += 3.0 * u * u * v * -0.8
	c += u * u * u * _arc_c3

	# the fixed dip fades when the line has its own shape
	var f := settings.stroke_follow
	c = lerpf(c, c * 0.5, clampf(_arc_bulge * f, 0.0, 1.0)) + _prof_at(u) * 1.2 * f
	return clampf(tip_height_for(rel) + a * c, 0.22, 1.85)


func _prof_at(u: float) -> float:
	if _arc_prof.size() < 2:
		return 0.0
	var x := clampf(u, 0.0, 1.0) * float(_arc_prof.size() - 1)
	var i := mini(int(x), _arc_prof.size() - 2)
	return lerpf(_arc_prof[i], _arc_prof[i + 1], x - float(i))


func _shape_arc() -> void:
	var d := stroke.pts[stroke.size() - 1] - stroke.pts[0]
	var down := clampf(d.z / maxf(stroke.length, 0.01) * 1.5, -1.0, 1.0)   # +z is toward the camera

	var falling := maxf(down, 0.0)
	var rising := maxf(-down, 0.0)
	_arc_c0 = lerpf(1.0, 0.25, rising) + 0.3 * falling
	_arc_c3 = lerpf(0.5, -0.2, falling) + 0.7 * rising

	# pushed out bits lift the blade, pulled in ones dont drop it, close cuts need the room
	var r0 := Vector2(stroke.pts[0].x, stroke.pts[0].z).length()
	var r1 := Vector2(stroke.pts[stroke.size() - 1].x, stroke.pts[stroke.size() - 1].z).length()
	var r_mid := maxf((r0 + r1) * 0.5, 0.5)
	_arc_prof.resize(PROF_N + 1)
	_arc_bulge = 0.0
	for i in PROF_N + 1:
		var u := float(i) / float(PROF_N)
		var p := stroke.at(u * stroke.length)
		var out := (Vector2(p.x, p.z).length() - lerpf(r0, r1, u)) / r_mid * 1.5
		var bump := clampf(out, 0.0, 1.0)
		_arc_prof[i] = bump
		_arc_bulge = maxf(_arc_bulge, absf(bump))


func view_lift(p: Vector3, height: float) -> Vector3:
	var up := p + Vector3.UP * height
	var cam := rig.cam if rig != null else (get_viewport().get_camera_3d() if is_inside_tree() else null)
	if cam == null or settings.screen_lock <= 0.0:
		return up
	var d := cam.global_position - p
	if d.y < 0.5:
		return up
	return up.lerp(p + d * (height / d.y), settings.screen_lock)


func _keep_out(tip_v: Vector3, line_w: Vector3, height: float, h: Vector3) -> Vector3:
	const MIN_D := 0.4   # rarely kicks in now, close cuts barely lift
	var dl := Vector2(tip_v.x - h.x, tip_v.z - h.z).length()
	var dg := Vector2(line_w.x - h.x, line_w.z - h.z).length()
	if dl >= MIN_D or dg <= dl:
		return tip_v

	var up := line_w + Vector3.UP * height
	var lo := 0.0
	var hi := 1.0
	for i in 6:   # bisection
		var mid := (lo + hi) * 0.5
		var p := up.lerp(tip_v, mid)
		if Vector2(p.x - h.x, p.z - h.z).length() >= minf(MIN_D, dg):
			lo = mid
		else:
			hi = mid
	return up.lerp(tip_v, lo)


func _style(lean_x: float, roll_deg: float, grip: float) -> void:
	var sp := pose()
	if sp == null:
		return
	sp.lean_extra = lean_x
	sp.roll = deg_to_rad(roll_deg)
	sp.grip_target = grip


func _set_back(from_rel: Vector3) -> void:
	var c := Vector3(from_rel.x, 0.0, from_rel.z)
	if c.length() > 0.05:
		_back = -c.normalized()
	elif player != null:
		_back = -dir_of(player.facing)


func _start_swing_common() -> void:
	state = SWING
	swings += 1
	recover_total = 0.0
	_t = 0.0
	swing_s = 0.0
	_have_prev = false
	trail.clear()
	trail.life = settings.trail_time
	_hop = rad_to_deg(stroke.sweep()) >= settings.hop_threshold
	_voice_prev_tip = Vector3.INF
	swing_started.emit()


# looping blade tone, louder and higher the faster the tip moves

const VOICE_SPEED_FULL := 14.0   # m/s, full volume and top pitch

var _voice: AudioStreamPlayer3D = null
var _voice_prev_tip := Vector3.INF
var _voice_k := 0.0


func _voice_step(dt: float) -> void:
	var moving := (state == SWING and phase != WIND) or state == DASH
	var sp := pose()
	var tip_now := sp.last_tip if sp != null and sp.has_tip else Vector3.INF
	var speed := 0.0
	if moving and tip_now != Vector3.INF and _voice_prev_tip != Vector3.INF:
		speed = minf(tip_now.distance_to(_voice_prev_tip) / maxf(dt, 1e-4), 45.0)   # a tip jump is no speed
	_voice_prev_tip = tip_now if moving else Vector3.INF
	if _voice != null and is_instance_valid(_voice) and not _voice.playing: _voice.play()

	var want := clampf(speed / VOICE_SPEED_FULL, 0.0, 1.0) if moving else 0.0
	_voice_k = lerpf(_voice_k, want, 1.0 - exp(-dt * (30.0 if want > _voice_k else 12.0)))

	if _voice_k < 0.01:
		if _voice != null and is_instance_valid(_voice):
			_voice.queue_free()
		_voice = null
		return
	if _voice == null or not is_instance_valid(_voice):
		_voice = Sfx.loop_voice(self, "swing_loop", hero_pos() + Vector3.UP * 0.9)
		if _voice == null:
			return
	_voice.global_position = tip_now if tip_now != Vector3.INF else hero_pos() + Vector3.UP * 0.9
	_voice.volume_db = Sfx.GAIN.get("swing_loop", 0.0) + lerpf(-24.0, 0.0, sqrt(_voice_k))
	_voice.pitch_scale = lerpf(0.75, 1.35, _voice_k)


func _begin_path_swing() -> void:
	live = false
	_set_back(stroke.closest())
	_start_swing_common()

	var sp := pose()
	var now_tip := (sp.last_tip if sp != null and sp.has_tip
			else hero_pos() + dir_of(player.facing if player != null else 0.0) * 0.8)
	_wind_from = now_tip - hero_pos()
	_wind_from.y = 0.0
	_wind_h = clampf(now_tip.y - (player.global_position.y if player != null else 0.0), 0.2, 1.4)
	var gap := _wind_from.distance_to(stroke.pts[0])

	_wind_time = clampf(0.07 + gap / (settings.swing_speed * 1.6), 0.08, 0.16) + 0.05 * settings.windup
	_path_time = maxf(0.1, stroke.length / maxf(settings.swing_speed, 0.1))
	_over_d = (clampf(0.04 * settings.swing_speed * (1.0 - settings.swing_ease * 0.7), 0.05, 0.35)
			* (0.5 + 0.7 * settings.follow_through))
	_over_time = 0.07 + 0.08 * settings.follow_through

	var len_k := clampf(stroke.length / 2.5, 0.35, 1.0)
	var curve_k := 0.6 + 0.4 * clampf(stroke.sweep() / PI, 0.0, 1.0)
	var speed_k := clampf(settings.swing_speed / 22.0, 0.7, 1.3)
	_arc_k = len_k * curve_k * speed_k
	_shape_arc()

	_grip = (settings.two_hand * smoothstep(deg_to_rad(55.0), deg_to_rad(95.0), stroke.sweep())
			if stroke.length > 1.2 else 0.0)
	punch = _punch_kind() if Loadout.fists() else -1
	if punch == 0:   # jab, quick and short
		_path_time *= 0.55
		_wind_time = 0.06
	elif punch == 2:
		_hop = true
	if punch >= 0:
		_grip = 0.0

	phase = WIND
	line.set_cut(-1.0)
	ring.set_alpha(settings.ring_alpha)
	_meter_off()
	_step_path(0.0)


func _begin_live() -> void:
	live = true
	_set_back(stroke.pts[0])
	_start_swing_common()
	_arc_k = 1.0
	_arc_c0 = 1.0
	_arc_c3 = 0.5
	_arc_prof.clear()
	_arc_bulge = 0.0
	_grip = 0.0
	punch = -1
	_over_time = 0.07 + 0.08 * settings.follow_through
	_over_d = (clampf(0.04 * settings.swing_speed * (1.0 - settings.swing_ease * 0.7), 0.05, 0.35)
			* (0.5 + 0.7 * settings.follow_through))
	phase = PATH
	_live_tip = stroke.pts[0]
	line.set_stroke(stroke)


func _finish_path() -> void:
	phase = OVER
	_t = 0.0
	stroke_len = stroke.length
	recover_total = settings.recovery_for(stroke_len)
	recover_left = recover_total
	line.fade_out(0.15)
	_meter_off()
	ring.set_alpha(settings.ring_alpha)


func _step_path(dt: float) -> void:
	_t += dt
	var s_before := swing_s
	var h := hero_pos()
	var ground_y := player.global_position.y if player != null else 0.0
	var rel := Vector3.ZERO
	var tan := Vector3.ZERO
	var height := settings.tip_height
	var off_rel := Vector3.ZERO
	var off := Vector3.INF
	var hop_y := 0.0
	var cutting := false

	match phase:
		WIND:
			var u := clampf(_t / _wind_time, 0.0, 1.0)
			var t0 := stroke.tangent(0.0)
			var h0 := _arc_h(0.0, stroke.pts[0])
			var coil := 0.35 * settings.windup
			var chamber := stroke.pts[0] - t0 * coil
			var ua := 0.62 if coil > 0.01 else 0.0
			if u < ua:
				var e := smoothstep(0.0, 1.0, u / ua)
				rel = _wind_from.lerp(chamber, e)
				height = lerpf(_wind_h, h0 + coil, e)
			else:
				var e := pow((u - ua) / maxf(1.0 - ua, 0.01), 2.0)
				rel = chamber.lerp(stroke.pts[0], e)
				height = lerpf(h0 + coil, h0, e)
			tan = t0
			off_rel = stroke.pts[0]
			_style(-settings.blade_snap, 0.0, _grip)

			off = _window_offset(0.0, settings.swing_speed * 0.15)
			if u >= 1.0:
				phase = PATH
				_t = 0.0

		PATH:
			if live:
				_live_tip = _live_tip.lerp(stroke.pts[stroke.size() - 1],
						1.0 - exp(-dt / maxf(0.012, settings.follow_lag * 0.4)))
				rel = _live_tip
				swing_s = stroke.length
				tan = stroke.tangent(stroke.length)
				off_rel = rel
				height = (tip_height_for(rel)
						+ settings.blade_arc * 0.5 * (1.0 - smoothstep(0.0, 1.5, stroke.length)))
				_style(0.0, 0.0, 0.0)
				if stroke.full and _live_tip.distance_to(stroke.pts[stroke.size() - 1]) < 0.05:
					_finish_path()
			else:
				var u := clampf(_t / _path_time, 0.0, 1.0)
				swing_s = stroke.length * _ease(u)
				rel = stroke.at(swing_s)
				tan = stroke.tangent(swing_s)

				off = _window_offset(swing_s - 0.3,
						swing_s + settings.swing_speed * maxf(settings.follow_lag * 1.5, 0.06), true)
				off = _fit_offset(off, stroke.at(swing_s + settings.swing_speed * settings.follow_lag * 0.7))
				if _hop:
					hop_y = settings.hop_height * sin(PI * clampf((u - 0.2) / 0.6, 0.0, 1.0))
				line.set_cut(swing_s)
				var su := swing_s / maxf(stroke.length, 0.01)
				height = _arc_h(su, rel)
				if punch == 2:
					height = lerpf(0.3, 1.55, su)
				elif punch >= 0:
					height = 1.0 + 0.1 * sin(PI * su)

				_style(settings.blade_snap * lerpf(-1.0, 1.0, smoothstep(0.2, 0.75, su)), 0.0, _grip)
				if u >= 1.0:
					_finish_path()
			cutting = true

		OVER:
			var u := clampf(_t / maxf(_over_time, 0.03), 0.0, 1.0)
			var end := stroke.pts[stroke.size() - 1] if not live else _live_tip
			tan = stroke.tangent(stroke.length)
			rel = end + tan * _over_d * (1.0 - (1.0 - u) * (1.0 - u))
			var h_end := _arc_h(1.0, end) if not live else tip_height_for(end)
			height = (h_end
					+ settings.blade_arc * _arc_k * 0.25 * settings.follow_through * sin(PI * 0.5 * u))
			if punch == 2:
				height = 1.55
			elif punch >= 0:
				height = 1.05
			off_rel = end
			_style(settings.blade_snap, settings.wrist_roll * smoothstep(0.0, 1.0, u), 0.0)
			if u >= 1.0:
				_end_swing()
				return

	# line_w is what cuts, tip_w is just where the blade shows
	var line_w := h + rel + Vector3.UP * ground_y
	var sp_k := pose()
	var body_now := h + (sp_k.root_off * sp_k.w if sp_k != null else Vector3.ZERO)
	var tip_w := _keep_out(view_lift(line_w, height), line_w, height, body_now)

	if _have_prev and cutting and dt > 0.0:
		var hilt_now := _hilt_now(h, rel)
		var c := prop_contact(_hilt_prev, _tip_prev, hilt_now, tip_w, _line_prev, line_w)
		if not c.is_empty():
			var f: float = c["f"]
			var speed := Vector2(line_w.x - _line_prev.x, line_w.z - _line_prev.z).length() / dt
			var tip_f := _tip_prev.lerp(tip_w, f)
			var line_f := _line_prev.lerp(line_w, f)
			var hilt_f := _hilt_prev.lerp(hilt_now, f)
			if f > 0.001 and speed >= settings.min_cut_speed:
				tip = tip_f
				var cd := line_f - _line_prev
				cd.y = 0.0
				_cut_poly(PackedVector2Array([
						_v2(_hilt_prev), _v2(_line_prev), _v2(line_f), _v2(hilt_f)]), cd, speed)
			_bounce(c, tip_f, tip_w - _tip_prev, speed, s_before)
			return

	tip_rel = rel
	tip_tan = tan
	tip = tip_w
	root_off = _clear_of_enemies(h, off if off != Vector3.INF else root_offset_for(off_rel))
	var new_blade := yaw_of(rel) if Vector2(rel.x, rel.z).length() > 0.05 else blade
	omega = wrapf(new_blade - blade, -PI, PI) / maxf(dt, 1e-4)
	blade = new_blade
	_drive(true, tip, tan, root_off, crouch_for(rel), hop_y, true)

	var hilt_w := _hilt_now(h, rel)
	if _have_prev and cutting and dt > 0.0:
		var speed := Vector2(line_w.x - _line_prev.x, line_w.z - _line_prev.z).length() / dt
		if speed >= settings.min_cut_speed:
			var a := _v2(_line_prev)
			var b := _v2(line_w)
			if punch >= 0:
				a = _fist_reach(_v2(_hilt_prev), a)
				b = _fist_reach(_v2(hilt_w), b)
			var poly := PackedVector2Array([_v2(_hilt_prev), a, b, _v2(hilt_w)])
			var cut_dir := line_w - _line_prev
			cut_dir.y = 0.0
			_cut_poly(poly, cut_dir, speed)

	if phase != WIND:
		_trail_sample()
	_tip_prev = tip
	_line_prev = line_w
	_hilt_prev = hilt_w
	_have_prev = true


func _hilt_now(h: Vector3, rel: Vector3) -> Vector3:
	var sp := pose()
	if sp != null and sp.has_tip:
		return sp.last_hand
	var flat := Vector3(rel.x, 0, rel.z)
	return h + flat.normalized() * minf(hilt, flat.length() * 0.5) if flat.length() > 0.01 else h


func _trail_sample() -> void:
	var sp := pose()
	if sp != null and sp.has_tip:
		var a := sp.last_hand
		var b := sp.last_tip
		var d := b - a
		var bl := blade_len()
		var start := a + d.normalized() * maxf(0.0, d.length() - bl) if d.length() > 0.01 else a
		trail.add_sample(start, b)
	else:
		trail.add_sample(hero_pos() + Vector3.UP * blade_height, tip)


func _end_swing() -> void:
	state = RECOVER
	_drive(false)
	if player != null:
		player.dash_to = Vector3.INF
		player.collision_mask = Player.MASK_NORMAL

	if recover_total <= 0.0:
		recover_total = settings.recovery_for(stroke_len)
		recover_left = recover_total
	swing_ended.emit(stroke_len)


func _update_meter() -> void:
	var left := stroke.ink_left() / maxf(0.01, stroke.ink)
	ring.set_meter(true, left, _meter_start, 1.0, meter_span())


func _meter_off() -> void:
	ring.set_meter(false, 0.0, 0.0, 1.0, 0.0)
	ring.set_alpha(settings.ring_alpha)


func _begin_dash() -> void:
	_new_path()
	_launch_dash()
	_extend_path()


func _begin_plan() -> void:
	_new_path()
	state = PLAN
	_extend_path()


func _new_path() -> void:
	path = PackedVector3Array([hero_pos()])
	path_len = 0.0
	dash_s = 0.0
	stroke_len = 0.0
	recover_total = 0.0
	_drawing = true
	_meter_start = SwingRing.angle_of(_now_world - _start_world)


func _launch_dash() -> void:
	_dash_prev = hero_pos()
	_dash_over = 0.0
	dash_s = 0.0
	trail.clear()
	trail.life = settings.trail_time * 1.6
	state = DASH
	swings += 1
	if player != null:
		player.collision_mask = Player.MASK_DASH
	_draw_path()
	swing_started.emit()


func _clear_path() -> void:
	path_im.clear_surfaces()
	_drawn_n = 0


func _extend_path() -> void:
	var want := path[0] + (_now_world - _start_world)
	want.y = 0.0
	var last := path[path.size() - 1]
	var step := want.distance_to(last)
	if step < 0.1:
		return

	var left := max_len() - path_len
	if step >= left:
		want = last + (want - last).normalized() * left
		step = left
		_drawing = false
		if state == DASH:
			juice.draw_slowmo = 1.0
			juice._apply()
	if step <= 0.001:
		return

	path.append(want)
	path_len += step
	stroke_len = path_len
	if state == PLAN:
		ring.set_meter(true, path_len / maxf(0.01, max_len()), _meter_start, 1.0, meter_span())
		_draw_path()


func _path_point(s: float) -> Vector3:
	var acc := 0.0
	for i in path.size() - 1:
		var seg := path[i].distance_to(path[i + 1])
		if acc + seg >= s:
			return path[i].lerp(path[i + 1], (s - acc) / maxf(seg, 1e-5))
		acc += seg
	return path[path.size() - 1]


func _step_dash(dt: float) -> void:
	var pos := hero_pos()

	var moved := pos - _dash_prev
	if moved.length() > 0.01:
		var dir := moved.normalized()
		_cut_capsule(_v2(_dash_prev), _v2(pos), settings.dash_cut_width, dir,
				moved.length() / maxf(dt, 1e-4))
		var want := yaw_of(dir) - 1.0      # sword held out right and a bit ahead
		var turn := wrapf(want - blade, -PI, PI)
		blade = wrapf(blade + turn * (1.0 - exp(-20.0 * dt)), -PI, PI)
		omega = turn / maxf(dt, 1e-5) * 0.3
		var h := pos + dir_of(blade) * 0.4
		var t := pos + dir_of(blade) * (0.4 + blade_len())
		trail.add_sample(h + Vector3.UP * blade_height, t + Vector3.UP * blade_height)
		tip = t
	_dash_prev = pos

	dash_s = minf(dash_s + settings.dash_speed * dt, path_len)
	var target := _path_point(dash_s)
	if player != null:
		player.dash_to = target
	var gy := player.global_position.y if player != null else 0.0

	var du := dash_s / maxf(path_len, 0.01)
	var dv := 1.0 - du
	var arc := settings.blade_arc * 0.6 * (dv * dv * dv + 3.0 * du * dv * dv * -0.6
			+ 3.0 * du * du * dv * -0.6 + du * du * du * 0.5)
	_style(settings.blade_snap * lerpf(-1.0, 1.0, smoothstep(0.2, 0.75, du)),
			settings.wrist_roll * smoothstep(0.8, 1.0, du) if not _drawing else 0.0, 0.0)
	var dash_tip := (pos + dir_of(blade) * 1.35
			+ Vector3.UP * (gy + clampf(blade_height * 0.85 + arc, 0.3, 1.6)))
	_drive(true, dash_tip, dir_of(blade + PI * 0.5), Vector3.ZERO, 0.0, 0.0, false)
	ring.set_meter(true, path_len / maxf(0.01, max_len()), _meter_start, 1.0, meter_span())
	if path.size() != _drawn_n or absf(dash_s - _drawn_s) > 0.15:
		_draw_path()

	# a prop may block the last bit
	if not _drawing and dash_s >= path_len - 0.001:
		_dash_over += dt
		if pos.distance_to(target) < 0.35 or _dash_over > 0.2:
			_clear_path()
			_meter_off()
			_end_swing()


func _draw_path() -> void:
	_drawn_n = path.size()
	_drawn_s = dash_s
	path_im.clear_surfaces()
	if path.size() < 2:
		return
	var th := JunkTheme.get_default()
	var verts := PackedVector3Array()
	var acc := 0.0
	var w := 0.07
	var y := Vector3.UP * 0.03
	var plan := state == PLAN

	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var seg := a.distance_to(b)

		if acc + seg < dash_s:
			acc += seg
			continue
		var s0 := acc
		if acc < dash_s:
			a = a.lerp(b, (dash_s - acc) / maxf(seg, 1e-5))
			s0 = dash_s
		acc += seg
		var d := (b - a)
		if d.length() < 1e-4:
			continue
		var side := Vector3(-d.z, 0, d.x).normalized() * w

		if not plan:
			for v in [a - side, a + side, b + side, a - side, b + side, b - side]:
				verts.append(v + y)
			continue

		# 0.28 m on, 0.16 m off
		var dn := d.normalized()
		var t := 0.0
		var dl := d.length()
		while t < dl:
			var ph := fmod(s0 + t, 0.44)
			var on := ph < 0.28
			var run := minf((0.28 - ph) if on else (0.44 - ph), dl - t)
			if on and run > 0.01:
				var p0 := a + dn * t
				var p1 := a + dn * (t + run)
				for v in [p0 - side, p0 + side, p1 + side, p0 - side, p1 + side, p1 - side]:
					verts.append(v + y)
			t += maxf(run, 0.01)

	if verts.is_empty():
		return
	var cols := PackedColorArray()
	cols.resize(verts.size())
	cols.fill(Color(th.slash_trail, 0.65 if plan else 0.8))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	path_im.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


func _v2(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _targets() -> Array[CyborgDummy]:
	if spawner != null:
		return spawner.all()
	var out: Array[CyborgDummy] = []
	for n in get_tree().get_nodes_in_group("enemy"):
		if n is CyborgDummy and (n as CyborgDummy).alive:
			out.append(n)
	return out


func _cut_poly(poly: PackedVector2Array, dir: Vector3, speed: float) -> void:
	for d in _targets():
		_resolve(d, d.parts_hit_by_poly(poly), dir, speed)
	for n in get_tree().get_nodes_in_group("cuttable"):
		n.call("blade_poly", poly, dir, speed)


func _cut_capsule(a: Vector2, b: Vector2, r: float, dir: Vector3, speed: float) -> void:
	for d in _targets():
		_resolve(d, d.parts_hit_by_capsule(a, b, r), dir, speed)
	for n in get_tree().get_nodes_in_group("cuttable"):
		n.call("blade_capsule", a, b, r, dir, speed)


func impact_for(speed: float) -> float:
	return clampf(speed / maxf(0.1, settings.impact_ref_speed), 0.35, 1.8)


func _resolve(d: CyborgDummy, hits: Array[String], dir: Vector3, speed: float) -> void:
	if hits.is_empty():
		return
	var c: Array = d.hit_circle(hits[0])
	var at := Vector3((c[0] as Vector2).x, maxf(0.5, tip.y), (c[0] as Vector2).y)
	var k := impact_for(speed)
	if player != null and player.has_meta("berserker_active"):
		k = minf(k * 2.2, 1.8)
	var res := d.apply_cut(hits, dir, k)
	if res == "":
		return
	cuts += 1
	last_impact = k
	last_hit_speed = speed

	var hi := settings.hit_impact
	var wf := 0.7 if Loadout.picked == 0 else (1.4 if Loadout.picked == 2 else 1.0)
	juice.hitstop(settings.hitstop_ms * hi * wf * clampf(0.5 + 0.5 * k, 0.6, 1.5))
	juice.shake(settings.shake * hi * wf * k * (1.6 if res == "kill" else 1.0), settings.shake_time, dir)
	_impact(at, res == "kill", k, Color(0, 0, 0, 0), clampf(0.6 + 0.4 * hi, 0.4, 1.6))
	if res == "kill":
		kills += 1
		juice.slowmo(settings.kill_slowmo, settings.kill_slowmo_time)
		_impact(at, true, k, Color(1, 0.95, 0.8, 1), 1.4, 0.18)
	cut.emit(d, res)


static var _flash_mesh: QuadMesh
static var _impact_mat: ShaderMaterial


# no texture on purpose, a gradienttexture broke the webgl context
static func impact_material() -> ShaderMaterial:
	if _impact_mat == null:
		_impact_mat = ShaderMaterial.new()
		_impact_mat.shader = load("res://art/shaders/impact.gdshader")
		_impact_mat.set_shader_parameter("rim",
				JunkTheme.get_default().slash_core.lerp(JunkTheme.get_default().slash_trail, 0.5))
		_impact_mat.render_priority = 3
	return _impact_mat


func _impact(at: Vector3, big: bool, k := 1.0, rim := Color(0, 0, 0, 0), size := 1.0, dur := 0.13) -> void:
	if has_meta("no_impact"):
		return
	if _flash_mesh == null:
		_flash_mesh = QuadMesh.new()
		_flash_mesh.size = Vector2.ONE

	var m := impact_material().duplicate() as ShaderMaterial
	if rim.a > 0.0:
		m.set_shader_parameter("rim", rim)
	var mi := MeshInstance3D.new()
	mi.mesh = _flash_mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	add_child(mi)
	mi.global_position = at
	var s0 := (0.5 if not big else 0.8) * clampf(0.7 + 0.3 * k, 0.75, 1.3) * size
	mi.scale = Vector3.ONE * s0

	var tw := mi.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * s0 * 3.2, dur).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("fade", v), 1.0, 0.0, dur)
	tw.chain().tween_callback(mi.queue_free)


# {} or the contact: position, normal, collider, prop, f = share of the move still clear
func prop_contact(h0: Vector3, t0: Vector3, h1: Vector3, t1: Vector3,
		g0 := Vector3.INF, g1 := Vector3.INF) -> Dictionary:
	if not is_inside_tree():
		return {}
	var space := get_world_3d().direct_space_state
	var move := maxf(t0.distance_to(t1), h0.distance_to(h1))
	var n := clampi(ceili(move / maxf(sweep_step, 0.02)), 1, 64)
	var gy := player.global_position.y if player != null else 0.0

	var blade_low := minf(minf(h0.y, h1.y), minf(t0.y, t1.y)) - gy
	var need := minf(settings.clang_height, maxf(blade_low, 0.0))

	# low rays follow the drawn ground line when given
	var ground_line := g0 != Vector3.INF and g1 != Vector3.INF
	if ground_line:
		n = clampi(maxi(n, ceili(g0.distance_to(g1) / maxf(sweep_step, 0.02))), 1, 64)

	var prev_t := t0
	var prev_g := g0 if ground_line else t0
	for j in n + 1:
		var u := float(j) / n
		var hj := h0.lerp(h1, u)
		var tj := t0.lerp(t1, u)
		var gj := g0.lerp(g1, u) if ground_line else tj
		var r := _junk_ray(space, hj, tj)
		if r.is_empty():
			r = _junk_ray(space, _low(hj), _low(gj), need)
		if r.is_empty() and j > 0:
			r = _junk_ray(space, prev_t, tj)
			if r.is_empty():
				r = _junk_ray(space, _low(prev_g), _low(gj), need)
		if not r.is_empty():
			r["f"] = maxf(0.0, float(j - 1) / n)
			return r
		prev_t = tj
		prev_g = gj
	return {}


func _low(p: Vector3) -> Vector3:
	return Vector3(p.x, (player.global_position.y if player != null else 0.0) + low_ray_y, p.z)


# min_top skips junk lower than that, taller stuff behind still hits
func _junk_ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, min_top := 0.0) -> Dictionary:
	if a.distance_squared_to(b) < 1e-6:
		return {}
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	var ex: Array[RID] = []
	if player != null:
		ex.append(player.get_rid())
	q.exclude = ex

	for i in 6:
		var r := space.intersect_ray(q)
		if r.is_empty():
			return {}
		var prop := junk_of(r["collider"])
		if prop != null and (min_top <= 0.0 or top_height(r["collider"]) >= min_top - 0.001):
			r["prop"] = prop
			return r
		ex.append(r["rid"])
		q.exclude = ex
	return {}


func top_height(body: Object) -> float:
	var co := body as CollisionObject3D
	if co == null:
		return 0.0
	var top := -INF
	for c in co.get_children():
		var cs := c as CollisionShape3D
		if cs == null or cs.shape == null or cs.disabled:
			continue
		var box := _shape_aabb(cs.shape)
		top = maxf(top, (cs.global_transform * box).end.y)
	if top == -INF:
		return 0.0
	return top - (player.global_position.y if player != null else 0.0)


static func _shape_aabb(sh: Shape3D) -> AABB:
	if sh is BoxShape3D:
		var e := (sh as BoxShape3D).size
		return AABB(-e * 0.5, e)
	if sh is CylinderShape3D:
		var cy := sh as CylinderShape3D
		return AABB(Vector3(-cy.radius, -cy.height * 0.5, -cy.radius),
				Vector3(cy.radius * 2.0, cy.height, cy.radius * 2.0))
	if sh is CapsuleShape3D:
		var ca := sh as CapsuleShape3D
		return AABB(Vector3(-ca.radius, -ca.height * 0.5, -ca.radius),
				Vector3(ca.radius * 2.0, ca.height, ca.radius * 2.0))
	if sh is SphereShape3D:
		var r := (sh as SphereShape3D).radius
		return AABB(-Vector3.ONE * r, Vector3.ONE * r * 2.0)
	var dm := sh.get_debug_mesh()
	return dm.get_aabb() if dm != null else AABB()


static func junk_of(o: Object) -> JunkProp:
	if o == null or not is_instance_valid(o) or not (o is Node):
		return null
	var p := (o as Node).get_parent()
	return p as JunkProp if p is JunkProp else null


func _bounce(c: Dictionary, tip_c: Vector3, motion: Vector3, speed: float, s_before: float) -> void:
	var f: float = c["f"]
	var k := impact_for(speed)
	var h := hero_pos()
	var gy := player.global_position.y if player != null else 0.0

	var mdir := Vector3(motion.x, 0.0, motion.z)
	if mdir.length() < 1e-3:
		mdir = tip_tan if tip_tan.length() > 0.01 else dir_of(blade)
	mdir = mdir.normalized()

	_bounce_dir = mdir
	_bounce_h = clampf(tip_c.y - gy, 0.2, 1.5)
	_bounce_from = Vector3(tip_c.x - h.x, 0.0, tip_c.z - h.z)
	var back := settings.bounce_back * settings.bounce_strength
	_bounce_to = _bounce_from - mdir * back
	if not live:
		var cs := lerpf(s_before, swing_s, f)
		swing_s = cs
		var along := stroke.at(maxf(0.0, cs - back))
		# straight back if the line starts at the junk
		if along.distance_to(_bounce_from) >= back * 0.5:
			_bounce_to = along
	_bounce_root = root_off
	_style(0.0, 0.0, 0.0)

	state = STUN
	stun_total = settings.stun_time
	stun_left = stun_total
	_stun_t = 0.0
	bounces += 1
	stroke_len = swing_s if not live else stroke.length
	var at: Vector3 = c["position"]
	var normal: Vector3 = c["normal"]
	last_clang = {"at": at, "normal": normal, "prop": c["prop"], "collider": c["collider"],
			"f": f, "speed": speed, "power": k, "tip": tip_c}
	line.fade_out(0.12)
	_meter_off()

	juice.hitstop(settings.clang_hitstop_ms * clampf(0.6 + 0.4 * k, 0.7, 1.4))
	juice.shake(settings.clang_shake * k, settings.shake_time * 1.2, -mdir)
	clang.burst(at, normal, mdir, settings.sparks * clampf(0.6 + 0.4 * k, 0.7, 1.5))
	_impact(at, false, k, ClangFx.SPARK_COL, 1.35, 0.2)   # bigger and longer so it reads
	_shove(c["collider"], mdir, normal, k)
	if player != null:
		player.stunned = true
		clang.dizzy(player, stun_total)
	_play_sound(clang_sound, at, k)
	clanged.emit(at, c["prop"], k)
	_step_stun(0.0)


func _shove(collider: Object, mdir: Vector3, normal: Vector3, k: float) -> void:
	var rb := collider as RigidBody3D
	if rb == null or not rb.is_in_group("pushable"):
		return
	var into := Vector3(-normal.x, 0.0, -normal.z)
	var d := (mdir * 0.6 + (into.normalized() if into.length() > 0.01 else mdir) * 0.4).normalized()
	var v := settings.prop_shove * settings.bounce_strength * clampf(0.7 + 0.3 * k, 0.8, 1.4)
	if v <= 0.0:
		return
	rb.sleeping = false
	rb.apply_central_impulse(d * v * rb.mass)
	shoves += 1


func _play_sound(stream: AudioStream, at: Vector3, k: float) -> void:
	if stream == null:
		Sfx.play_at(self, "clang", at, 0.08, linear_to_db(clampf(0.6 + 0.4 * k, 0.5, 1.2)))
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = linear_to_db(clampf(0.6 + 0.4 * k, 0.5, 1.2))
	add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	p.play()


func _step_stun(dt: float) -> void:
	_stun_t += dt
	stun_left = maxf(0.0, stun_total - _stun_t)
	var h := hero_pos()
	var gy := player.global_position.y if player != null else 0.0
	var u := clampf(_stun_t / maxf(settings.recoil_time, 0.01), 0.0, 1.0)
	var e := 1.0 - pow(1.0 - u, 3.0)
	var k := clampf(_stun_t / maxf(stun_total, 0.001), 0.0, 1.0)

	var side := Vector3(-_bounce_dir.z, 0.0, _bounce_dir.x)
	var rel := _bounce_from.lerp(_bounce_to, e) + side * sin(_stun_t * 22.0) * 0.06 * (1.0 - k)
	tip_rel = rel
	tip_tan = -_bounce_dir
	tip = h + rel + Vector3.UP * (gy + _bounce_h + 0.12 * e)

	var knock := (-_bounce_dir * settings.stagger_back * settings.bounce_strength * e
			* (1.0 - smoothstep(0.6, 1.0, k)))
	root_off = _bounce_root.lerp(Vector3.ZERO, smoothstep(0.0, 1.0, k)) + knock
	_drive(true, tip, tip_tan, root_off, settings.crouch * 0.5, 0.0, true)
	var sp := pose()
	if sp != null:
		sp.stagger = ((1.0 - smoothstep(0.6, 1.0, k))
				* clampf(0.6 + 0.4 * settings.bounce_strength, 0.3, 1.4))
	ring.set_ready(k)
	if _stun_t >= stun_total:
		_end_stun()


func _end_stun() -> void:
	state = IDLE
	stun_left = 0.0
	stroke.reset()
	line.clear()
	trail.clear()
	ring.set_ready(1.0)
	_meter_off()
	if player != null:
		player.stunned = false
	var sp := pose()
	if sp != null:
		sp.stagger = 0.0
	clang.stop_dizzy()
	_drive(false)
	swing_ended.emit(stroke_len)

	if _home != Vector3.INF:
		recover_left = 0.0
		_start_home()


func _start_trip() -> void:
	state = TRAVEL
	_trip_t = 0.0
	if player != null:
		player.collision_mask = Player.MASK_DASH
		player.dash_to = Vector3(_stand.x, player.global_position.y, _stand.z)


func _step_travel(dt: float) -> void:
	_trip_t += dt
	var p := Vector3(player.global_position.x, 0.0, player.global_position.z) if player != null else _stand
	if p.distance_to(_stand) < 0.15 or _trip_t > 0.6:
		if player != null:
			player.dash_to = Vector3.INF
			player.collision_mask = Player.MASK_NORMAL
		_stand = p   # blocked, cut from where he got to
		_begin_path_swing()


func _start_home() -> void:
	state = HOME
	_trip_t = 0.0
	_stand = Vector3.INF
	stroke.reset()
	line.clear()
	if player != null:
		player.collision_mask = Player.MASK_DASH
		player.dash_to = Vector3(_home.x, player.global_position.y, _home.z)


func _step_home(dt: float) -> void:
	_trip_t += dt
	recover_left -= dt
	ring.set_ready(1.0 - maxf(recover_left, 0.0) / maxf(0.001, recover_total))
	var p := Vector3(player.global_position.x, 0.0, player.global_position.z) if player != null else _home
	if p.distance_to(_home) < 0.2 or _trip_t > 0.8:
		if player != null:
			player.dash_to = Vector3.INF
			player.collision_mask = Player.MASK_NORMAL
		_home = Vector3.INF
		if recover_left > 0.0:
			state = RECOVER
		else:
			state = IDLE
			ring.set_ready(1.0)


func _drive(active: bool, tip_w := Vector3.ZERO, tan := Vector3.ZERO, off := Vector3.ZERO,
		drop := 0.0, hop := 0.0, hold := false) -> void:
	var m := _model()
	if m == null or not m.has_method("drive_swing"):
		return
	var sp := pose()
	if sp != null:
		sp.stance_on = active and hold   # plant one foot, lunge with the other
		if not active:
			sp.lean_extra = 0.0
			sp.roll = 0.0
			sp.grip_target = 0.0
	m.call("drive_swing", active, tip_w, tan, off, drop, hop, hold, settings)


func _physics_process(dt: float) -> void:
	if player != null:
		ring.follow(player.global_position)
		var h := hero_pos()
		line.follow(Vector3(h.x, player.global_position.y, h.z))

	if absf(ring.radius - settings.ring_radius) > 0.001:
		ring.set_radius(settings.ring_radius)
	var drawing := state == DRAW or (state == SWING and live and phase == PATH)
	ring.set_alpha(settings.ring_alpha_draw if drawing else settings.ring_alpha)

	match state:
		SWING:
			_step_path(dt)
		DASH:
			_step_dash(dt)
		STUN:
			_step_stun(dt)
		RECOVER:
			recover_left -= dt
			ring.set_ready(1.0 - recover_left / maxf(0.001, recover_total))
			if _home != Vector3.INF and recover_total - recover_left >= settings.return_delay:
				_start_home()
			elif recover_left <= 0.0:
				state = IDLE
				ring.set_ready(1.0)
				stroke.reset()
		TRAVEL:
			_step_travel(dt)
		HOME:
			_step_home(dt)
		DRAW:
			pass
		_:
			pass
	_voice_step(dt)


func _punch_kind() -> int:
	var d := stroke.pts[stroke.size() - 1] - stroke.pts[0]
	if stroke.length > 0.8 and -d.z > 0.5 * stroke.length:   # drawn up the screen
		return 2
	if stroke.length < 0.9 and rad_to_deg(stroke.sweep()) < 40.0:
		return 0
	return 1
