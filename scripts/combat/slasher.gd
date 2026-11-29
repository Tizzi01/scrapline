class_name Slasher
extends Node3D
## THE SLASH. The finger IS the blade: the swing follows the drawn stroke live, every physics frame.
## While the finger moves, never only on lift. Two control modes (settings.mode, debug panel):
##
## MODE A, STICK and DRAW: the fixed stick moves Hinge; a stroke anywhere else (the right thumb, the.
## Mouse on PC) drives the blade around him inside the dotted SWING RANGE ring. The stroke is.
## Copied 1:1 (same size as on screen) and anchored behind the blade's start, so a straight flick.
## Becomes an arc in front of him. The blade turns toward the finger at up to swing_speed.
## MODE B, ONE FINGER: no stick. A stroke anywhere draws a dash line from Hinge (1:1, relative);.
## Time slows while the finger is down and Hinge dashes along the line live, cutting what it passes.
##
## Both: a stroke may be at most stroke_turns x the ring's circumference long (270 degrees), shown as.
## A cobalt arc filling up along the ring. After each swing there is a short RECOVERY scaled by the.
## Stroke length (the ring dims and refills). Every value is in settings/slash.tres.

signal cut(dummy: CyborgDummy, result: String)
signal swing_started
signal swing_ended(length: float)

enum { IDLE, ARMED, SWING, DASH, RECOVER }

@export var tuning: SlashSettings   ## Res://settings/slash.tres (a runtime copy is edited by the panel).
@export var player_path: NodePath
@export var rig_path: NodePath
@export var spawner_path: NodePath
@export var blade_height := 0.95    ## The cut and the trail happen at this height (m).
@export var hilt := 0.45            ## The trail starts this far from HINGE's centre (m).

var settings: SlashSettings
var player: Player
var rig: CamRig
var spawner: DummySpawner
var juice: Juice
var goo: GooFx
var trail: SlashTrail
var ring: SwingRing
var path_line: MeshInstance3D
var path_im := ImmediateMesh.new()

var state := IDLE
var blade := 0.0            ## Blade yaw (world, Player.facing convention).
var reach := 1.5            ## Blade tip distance from Hinge (m).
var omega := 0.0            ## Blade turn speed (rad / s).
var stroke_len := 0.0       ## Metres used in this stroke.
var recover_left := 0.0
var recover_total := 0.0
var cuts := 0
var kills := 0
var swings := 0
var tip := Vector3.ZERO
var _tip_prev := Vector3.ZERO
var _hilt_prev := Vector3.ZERO
var _start_screen := Vector2.ZERO
var _start_world := Vector3.ZERO
var _now_world := Vector3.ZERO
var _anchor := Vector3.ZERO     ## Mode A: cursor offset from Hinge at the stroke start.
var _meter_start := 0.0
var _meter_dir := 0.0
var _finger_down := false
# Mode B.
var path: PackedVector3Array = []
var path_len := 0.0
var dash_s := 0.0
var _drawing := false
var _dash_prev := Vector3.ZERO
var _dash_over := 0.0           ## Time spent at the end of the line (a prop may block the last part).
var _cut_this_stroke := {}      ## Dummy id to parts already cut in this stroke.


func _ready() -> void:
	process_physics_priority = 10   # After the Player moved.
	settings = (tuning if tuning != null else load("res://settings/slash.tres") as SlashSettings)
	settings = settings.duplicate() if settings != null else SlashSettings.new()
	if not player_path.is_empty():
		player = get_node_or_null(player_path) as Player
	if not rig_path.is_empty():
		rig = get_node_or_null(rig_path) as CamRig
	if not spawner_path.is_empty():
		spawner = get_node_or_null(spawner_path) as DummySpawner
	juice = Juice.new()
	juice.name = "Juice"
	add_child(juice)
	juice.rig = rig
	goo = GooFx.new()
	goo.name = "Goo"
	goo.settings = settings
	add_child(goo)
	trail = SlashTrail.new()
	trail.name = "Trail"
	add_child(trail)
	ring = SwingRing.new()
	ring.name = "Ring"
	ring.radius = settings.ring_radius
	add_child(ring)
	path_line = MeshInstance3D.new()
	path_line.name = "DashLine"
	path_line.top_level = true
	path_line.mesh = path_im
	path_line.material_override = SlashTrail.material()
	path_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(path_line)
	if spawner != null:
		spawner.goo = goo
		spawner.slash = settings


func mode_b() -> bool:
	return settings.mode == 1


func set_mode(m: int) -> void:
	cancel()
	settings.mode = m


func max_len() -> float:
	return settings.max_stroke()


func busy() -> bool:
	return state == SWING or state == DASH or state == ARMED


# ------------------------------------------------------------------ input (from SlashInput)

func press(screen: Vector2) -> void:
	_finger_down = true
	if state != IDLE:
		return
	state = ARMED
	_start_screen = screen
	_start_world = ground(screen)
	_now_world = _start_world
	if mode_b():
		juice.draw_slowmo = settings.draw_slowmo
		juice._apply()


func drag(screen: Vector2) -> void:
	if not _finger_down:
		return
	_now_world = ground(screen)
	if state == ARMED and screen.distance_to(_start_screen) >= settings.arm_px:
		if mode_b():
			_begin_dash()
		else:
			_begin_swing()
	if state == DASH and _drawing:
		_extend_path()


func release(_screen: Vector2) -> void:
	_finger_down = false
	if state == ARMED:
		state = IDLE
	elif state == SWING:
		_end_swing()
	elif state == DASH:
		_drawing = false
	juice.draw_slowmo = 1.0
	juice._apply()


func cancel() -> void:
	_finger_down = false
	_drawing = false
	state = IDLE
	juice.draw_slowmo = 1.0
	juice._apply()
	trail.clear()
	ring.set_meter(false, 0.0, 0.0, 1.0, 0.0)
	ring.set_ready(1.0)
	if player != null:
		player.dash_to = Vector3.INF
	_set_swing(false)


## Screen point to the ground plane (y = 0), through the camera.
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


static func ring_angle(v: Vector3) -> float:   ## The ring shader's angle convention.
	return atan2(v.z, v.x)


## Grip-to-tip length of HINGE's sword (measured from the attached katana), so the trail matches it.
func blade_len() -> float:
	if player != null:
		var pv := player.get_node_or_null("ModelPivot") as PlayerVisual
		if pv != null and pv.model != null and "blade_len" in pv.model:
			return float(pv.model.get("blade_len"))
	return 1.0


func hero_pos() -> Vector3:
	return Vector3(player.global_position.x, 0.0, player.global_position.z) if player != null else Vector3.ZERO


# ------------------------------------------------------------------ mode A

func _begin_swing() -> void:
	var move := _now_world - _start_world
	move.y = 0.0
	var d := move.normalized() if move.length() > 0.001 else Vector3.RIGHT
	# Anchor behind the stroke and out to the front side, so a straight line sweeps a wide arc in front.
	# (about 110 degrees, the tip near the ring); the whole blade from hilt to tip cuts.
	# The arc bulges toward the side of Hinge where the finger is (draw above him on screen = cut in.
	# Front, below him = cut behind); right on his line, toward where he faces.
	var side := Vector3(-d.z, 0, d.x)
	var rel := _start_world - hero_pos()
	rel.y = 0.0
	var pick := side.dot(rel)
	if absf(pick) < 0.3:
		pick = side.dot(dir_of(player.facing) if player != null else Vector3.FORWARD)
	if pick < 0.0:
		side = -side
	var r := settings.ring_radius
	_anchor = -d * r * 0.8 + side * r * 0.55 - move
	var start := _anchor + move
	blade = yaw_of(start)
	reach = clampf(start.length(), settings.min_reach * r, r)
	omega = 0.0
	stroke_len = 0.0
	_meter_start = ring_angle(start)
	_meter_dir = 0.0
	var h := hero_pos()
	tip = h + dir_of(blade) * reach
	_tip_prev = tip
	_hilt_prev = h + dir_of(blade) * hilt
	_cut_this_stroke.clear()
	trail.clear()
	trail.life = settings.trail_time
	state = SWING
	swings += 1
	swing_started.emit()


func _step_swing(dt: float) -> void:
	var h := hero_pos()
	var r := settings.ring_radius
	var cursor := _anchor + (_now_world - _start_world)
	cursor.y = 0.0
	var want_r := clampf(cursor.length(), settings.min_reach * r, r)
	var want_yaw := yaw_of(cursor) if cursor.length() > 0.05 else blade
	var max_turn := deg_to_rad(settings.swing_speed) * dt
	var turn := clampf(wrapf(want_yaw - blade, -PI, PI), -max_turn, max_turn)
	var prev_blade := blade
	var prev_reach := reach
	blade = wrapf(blade + turn, -PI, PI)
	reach = lerpf(reach, want_r, 1.0 - exp(-25.0 * dt))
	omega = turn / maxf(dt, 1e-5)
	var new_tip := h + dir_of(blade) * reach
	var new_hilt := h + dir_of(blade) * hilt
	# The stroke length is the blade tip's path relative to Hinge (in the ring area).
	var seg := (dir_of(blade) * reach).distance_to(dir_of(prev_blade) * prev_reach)
	var left := max_len() - stroke_len
	var ended := false
	if seg >= left and seg > 0.0:
		# Clamp the last step to the limit, then end the swing.
		var k := left / seg
		blade = wrapf(prev_blade + turn * k, -PI, PI)
		reach = lerpf(prev_reach, reach, k)
		new_tip = h + dir_of(blade) * reach
		new_hilt = h + dir_of(blade) * hilt
		seg = left
		ended = true
	stroke_len += seg
	if _meter_dir == 0.0 and absf(turn) > 0.002:
		_meter_dir = -signf(turn)   # Yaw grows counter-clockwise, the ring angle grows the other way.
	var speed := seg / maxf(dt, 1e-5)
	if speed >= settings.min_cut_speed:
		var poly := PackedVector2Array([_v2(_hilt_prev), _v2(_tip_prev), _v2(new_tip), _v2(new_hilt)])
		var cut_dir := (new_tip - _tip_prev)
		cut_dir.y = 0.0
		_cut_poly(poly, cut_dir)
	# The trail is as long as the steel (the katana measured at load), out at the tip.
	var trail_in := h + dir_of(blade) * maxf(hilt, reach - blade_len())
	trail.add_sample(trail_in + Vector3.UP * blade_height, new_tip + Vector3.UP * blade_height)
	_tip_prev = new_tip
	_hilt_prev = new_hilt
	tip = new_tip
	_visual(true, reach)
	ring.set_meter(true, stroke_len / maxf(0.01, max_len()), _meter_start, _meter_dir if _meter_dir != 0.0 else 1.0, settings.stroke_turns * TAU)
	if ended:
		_end_swing()


func _end_swing() -> void:
	recover_total = settings.recovery_for(stroke_len)
	recover_left = recover_total
	state = RECOVER
	_set_swing(false)
	ring.set_meter(false, 0.0, 0.0, 1.0, 0.0)
	if player != null:
		player.dash_to = Vector3.INF
		player.collision_mask = Player.MASK_NORMAL
	swing_ended.emit(stroke_len)


# ------------------------------------------------------------------ mode B

func _begin_dash() -> void:
	path = PackedVector3Array([hero_pos()])
	path_len = 0.0
	dash_s = 0.0
	stroke_len = 0.0
	_drawing = true
	_dash_prev = hero_pos()
	_dash_over = 0.0
	_cut_this_stroke.clear()
	trail.clear()
	trail.life = settings.trail_time * 1.6
	state = DASH
	swings += 1
	_meter_start = ring_angle(_now_world - _start_world)
	_meter_dir = 1.0
	if player != null:
		player.collision_mask = Player.MASK_DASH
	_extend_path()
	swing_started.emit()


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
		juice.draw_slowmo = 1.0
		juice._apply()
	path.append(want)
	path_len += step
	stroke_len = path_len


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
	# Cut along what Hinge actually passed this frame.
	var moved := pos - _dash_prev
	if moved.length() > 0.01:
		var dir := moved.normalized()
		_cut_capsule(_v2(_dash_prev), _v2(pos), settings.dash_cut_width, dir)
		var want := yaw_of(dir) - 1.0      # Sword held out to the right, a little ahead.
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
	_visual(true, 1.2)
	ring.set_meter(true, path_len / maxf(0.01, max_len()), _meter_start, _meter_dir, settings.stroke_turns * TAU)
	_draw_path()
	if not _drawing and dash_s >= path_len - 0.001:
		_dash_over += dt
		# Arrived, or a prop is in the way of the last part: the dash is over.
		if pos.distance_to(target) < 0.35 or _dash_over > 0.2:
			path_im.clear_surfaces()
			_end_swing()


func _draw_path() -> void:
	path_im.clear_surfaces()
	if path.size() < 2:
		return
	var th := JunkTheme.get_default()
	var verts := PackedVector3Array()
	var acc := 0.0
	var w := 0.07
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var seg := a.distance_to(b)
		if acc + seg < dash_s:
			acc += seg
			continue
		if acc < dash_s:
			a = a.lerp(b, (dash_s - acc) / maxf(seg, 1e-5))
		acc += seg
		var d := (b - a)
		if d.length() < 1e-4:
			continue
		var side := Vector3(-d.z, 0, d.x).normalized() * w
		var y := Vector3.UP * 0.03
		for v in [a - side, a + side, b + side, a - side, b + side, b - side]:
			verts.append(v + y)
	if verts.is_empty():
		return
	var c := Color(th.slash_trail, 0.8)
	path_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in verts:
		path_im.surface_set_color(c)
		path_im.surface_add_vertex(v)
	path_im.surface_end()


# ------------------------------------------------------------------ cutting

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


func _cut_poly(poly: PackedVector2Array, dir: Vector3) -> void:
	for d in _targets():
		_resolve(d, d.parts_hit_by_poly(poly), dir)


func _cut_capsule(a: Vector2, b: Vector2, r: float, dir: Vector3) -> void:
	for d in _targets():
		_resolve(d, d.parts_hit_by_capsule(a, b, r), dir)


func _resolve(d: CyborgDummy, hits: Array[String], dir: Vector3) -> void:
	if hits.is_empty():
		return
	var at := d.global_position + Vector3.UP * blade_height
	var c: Array = d.hit_circle(hits[0])
	at = Vector3((c[0] as Vector2).x, blade_height, (c[0] as Vector2).y)
	var res := d.apply_cut(hits, dir)
	if res == "":
		return
	cuts += 1
	juice.hitstop(settings.hitstop_ms)
	juice.shake(settings.shake * (1.6 if res == "kill" else 1.0), settings.shake_time, dir)
	_impact(at, res == "kill")
	if res == "kill":
		kills += 1
		juice.slowmo(settings.kill_slowmo, settings.kill_slowmo_time)
	cut.emit(d, res)


static var _flash_mesh: QuadMesh
static var _impact_mat: StandardMaterial3D


## The impact flash material (each flash uses a copy, so it can fade on its own).
static func impact_material() -> StandardMaterial3D:
	if _impact_mat == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.9), Color(0.6, 0.75, 1.0, 0.35), Color(0.6, 0.75, 1.0, 0.0)])
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		_impact_mat = StandardMaterial3D.new()
		_impact_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_impact_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_impact_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_impact_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_impact_mat.albedo_texture = tex
		_impact_mat.no_depth_test = true
	return _impact_mat


## A quick white-cobalt impact flash at the cut (real time, so it plays through the hit-stop).
func _impact(at: Vector3, big: bool) -> void:
	if _flash_mesh == null:
		_flash_mesh = QuadMesh.new()
		_flash_mesh.size = Vector2.ONE
	var m := impact_material().duplicate() as StandardMaterial3D
	var mi := MeshInstance3D.new()
	mi.mesh = _flash_mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	add_child(mi)
	mi.global_position = at
	var s0 := 0.5 if not big else 0.8
	mi.scale = Vector3.ONE * s0
	var tw := mi.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * s0 * 3.2, 0.13).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.13)
	tw.chain().tween_callback(mi.queue_free)


# ------------------------------------------------------------------ frame

func _visual(active: bool, r: float) -> void:
	_set_swing(active)
	if player == null:
		return
	var pv := player.get_node_or_null("ModelPivot") as PlayerVisual
	if pv != null:
		var out := clampf((r - 1.3) / maxf(0.1, settings.ring_radius - 1.3), 0.0, 1.0)
		pv.lunge = dir_of(blade) * out * settings.lunge if active and not mode_b() else Vector3.ZERO


func _set_swing(active: bool) -> void:
	if player == null:
		return
	var pv := player.get_node_or_null("ModelPivot") as PlayerVisual
	if pv == null or pv.model == null:
		return
	if pv.model.has_method("set_swing"):
		pv.model.call("set_swing", active, blade, omega, settings)
	if not active:
		pv.lunge = Vector3.ZERO


func _physics_process(dt: float) -> void:
	if player != null:
		ring.follow(player.global_position)
	if absf(ring.radius - settings.ring_radius) > 0.001:
		ring.set_radius(settings.ring_radius)
	match state:
		SWING:
			_step_swing(dt)
		DASH:
			_step_dash(dt)
		RECOVER:
			recover_left -= dt
			ring.set_ready(1.0 - recover_left / maxf(0.001, recover_total))
			if recover_left <= 0.0:
				state = IDLE
				ring.set_ready(1.0)
		_:
			_set_swing(false)
