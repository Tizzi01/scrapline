class_name SwingPose
extends SkeletonModifier3D
# procedural full-body swing on top of idle / run (until real swing clips exist)
# the slasher feeds a blade tip target, this bends HINGE so the KAGE tip lands on it

var hinge: Node   # hinge_model.gd (blade_len, tip_clearance, move_amount)
var ok := false
var runs := 0     # frames it changed the pose (tests)
var sword_axis_socket := Vector3.UP
var edge_axis_socket := Vector3.LEFT   # where the glowing edge faces, WeaponSocket.R space
var bones := {}

# ---- inputs (drive())
var swinging := false
var hold := false                 # mode A: facing held during the swing, handed over after
var tip_target := Vector3.ZERO    # world
var tip_tan := Vector3.ZERO       # world, flat, the way the tip moves
var root_target := Vector3.ZERO   # world flat body offset (step back / lunge)
var drop_target := 0.0            # hips drop (m)
var hop := 0.0                    # hop height now (m)
var tune: SlashSettings
var stance_on := false            # mode A: plant one foot, lunge with the other
var roll := 0.0                   # wrist roll of the blade about its own axis (rad)
var lean_extra := 0.0             # added to blade_lean, <0 blade trails, >0 snaps ahead
var grip_target := 0.0            # 0..1, off hand joins the grip (wide cuts)

# ---- state
var w := 0.0                      # 0 = pure animation .. 1 = full solve
var root_off := Vector3.ZERO      # applied (spring) body offset, world flat
var _root_off_v := Vector3.ZERO
var drop := 0.0
var _drop_v := 0.0
var root_yaw := 0.0               # whole-body turn on top of ModelPivot (rad)
var _root_yaw_v := 0.0
var twist := 0.0                  # waist twist on top of the root turn (rad)
var _twist_v := 0.0
var _total := 0.0                 # unwrapped yaw the chest wants (vs the pivot)
var _total_prev := 0.0
var _have_total := false
var cloth := 0.0
var _cloth_v := 0.0
var lean := 0.0
var close_k := 0.0                # 0..1 how close the cut is, drives arm pull-in and lean back
var arm_pull := 0.0               # pull-in used on the sword arm this frame (tests)
var elbow_bend := 0.0             # shoulder to hand / arm length, small = elbow bent (tests)
var _hold_was := false
var stagger := 0.0                # 0..1 clang stun wobble (slasher sets it)
var _stagger_t := 0.0

# ---- outputs (tests, slasher)
var last_tip := Vector3.ZERO      # KAGE tip as posed this frame (world)
var last_hand := Vector3.ZERO     # sword hand (world)
var has_tip := false
var tip_error := 0.0              # flat tip -> target distance (m, while solving)
var last_twist := 0.0             # chest twist applied last frame (rad)
var last_look := 0.0              # head turn applied last frame (rad)
var tip_lift := 0.0               # hand lift keeping a long blade off the ground (running)
var min_tip_y := 99.0             # lowest tip height seen (m, tests)
var steps_taken := 0
var foot_slide := 0.0             # biggest slide of a planted foot since reset (m, tests)
var feet := [{}, {}]              # per foot: plant, planted, t, from, to
var grip := 0.0                   # off-hand grip weight applied (0..1)
var stride := 0.0                 # planted foot -> lunging foot now (m, tests)
var max_stride_seen := 0.0        # longest stance since reset (m, tests)
var walk_steps := 0               # planted foot steps (only when a lunge can't reach)
var lunge_steps := 0              # lunge strides of the front foot
var slide_steps := 0              # back foot sliding up behind a long lunge
var anchor := -1                  # planted foot in the stance (0 left, 1 right, -1 none)
var _stance := false
var _start_mid := Vector3.ZERO
var _leg_len := 0.85
var _hip_h := 0.85
var _stance_drop := 0.0           # hip drop the planned stride needs (m)
var _stance_floor := 0.0          # hips can't sit higher than this drop for the stride now
var pelvis_extra := 0.0           # extra hip drop so no planted foot is out of reach (m, tests)
var _stance_settled := false      # after the swing: feet back under him, animation takes over

const BODY_OFF := 0.6             # body faces this far (rad) left of the blade, right-hand cut

# ---- tuning
@export_group("Feet")
@export var step_dist := 0.2  ## a planted foot steps when its natural spot is this far away (m)
@export var step_time := 0.11  ## how long one step takes (s)
@export var step_lift := 0.07  ## how high the foot lifts on a step (m)

@export_group("Stance")
@export var stance_drop := 0.06  ## hips sit this much lower during a swing, soft knees (m)
@export var hip_joint_room := 0.09  ## room for the hip joints off the body centre (m)
@export var lunge_foot_speed := 9.0  ## max speed of the lunge foot's landing spot in the air (m/s)
@export var walk_margin := 0.2  ## planted foot steps only this far past the longest lunge (m)
@export var retreat_margin := 0.05  ## backing off a close line: back foot steps this early (m)
@export var slide_margin := 0.05  ## long lunge: back foot slides up once the hips fall this short (m)


func setup(sk: Skeleton3D, sword_axis: Vector3, edge_axis := Vector3.LEFT) -> void:
	for n in ["Root", "Hips", "Spine", "Chest", "Neck", "Head", "HoodTip", "Flap", "SashTail", "Shoulder.R",
			"UpperArm.R", "LowerArm.R", "Hand.R", "WeaponSocket.R", "UpperArm.L", "LowerArm.L", "Hand.L",
			"UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R"]:
		bones[n] = sk.find_bone(n)
	ok = (bones["Chest"] >= 0 and bones["UpperArm.R"] >= 0
			and bones["Hand.R"] >= 0 and bones["WeaponSocket.R"] >= 0)

	# blade axis + edge side in socket space
	sword_axis_socket = sword_axis.normalized() if sword_axis.length() > 0.0 else Vector3.UP
	var e := edge_axis - sword_axis_socket * edge_axis.dot(sword_axis_socket)
	var e_fallback := sword_axis_socket.cross(Vector3.FORWARD).normalized()
	edge_axis_socket = e.normalized() if e.length() > 1e-3 else e_fallback
	for f in feet:
		f["planted"] = false


# the slasher's per-frame order (through hinge_model.drive_swing)
func drive(on: bool, tip_w: Vector3, tan: Vector3, off: Vector3, drop_m: float, hop_m: float,
		hold_body: bool, t: SlashSettings) -> void:
	swinging = on
	tune = t
	if on:
		tip_target = tip_w
		tip_tan = Vector3(tan.x, 0.0, tan.z)
		root_target = Vector3(off.x, 0.0, off.z)
		drop_target = drop_m
		hop = hop_m
		hold = hold_body
	else:
		root_target = Vector3.ZERO
		drop_target = 0.0
		hop = 0.0


func reset_metrics() -> void:
	foot_slide = 0.0
	steps_taken = 0
	tip_error = 0.0
	max_stride_seen = 0.0
	walk_steps = 0
	lunge_steps = 0
	slide_steps = 0


func _process_modification_with_delta(delta: float) -> void:
	if not ok or hinge == null:
		return
	var sk := get_skeleton()
	if sk == null:
		return

	# blend weight in / out, tell hinge
	var t := tune if tune != null else SlashSettings.new()
	var rate := 14.0 if swinging else maxf(1.5, t.body_speed / 6.0)
	w = move_toward(w, 1.0 if swinging else 0.0, delta * rate)
	hinge.set("swing_w", w)
	hinge.set("swing_active", swinging)
	hinge.set("swing_hold", hold and (swinging or w > 0.0))

	# solve or rest
	if w > 0.002:
		_solve(sk, minf(delta, 1.0 / 20.0), t)
	else:
		_rest()
	if w < 0.05:
		_clear_tip(sk, delta)
	_measure(sk)


func _rest() -> void:
	root_off = Vector3.ZERO
	_root_off_v = Vector3.ZERO
	drop = 0.0
	_drop_v = 0.0
	root_yaw = 0.0
	_root_yaw_v = 0.0
	twist = 0.0
	_twist_v = 0.0
	_have_total = false
	cloth = 0.0
	_cloth_v = 0.0
	hold = false
	_hold_was = false
	_stance = false
	anchor = -1
	grip = 0.0
	for f in feet:
		f["planted"] = false
		f.erase("to")
	hinge.set("swing_hold", false)


static func _spring(x: float, v: float, target: float, om: float, z: float, dt: float) -> Vector2:
	v += (om * om * (target - x) - 2.0 * z * om * v) * dt
	return Vector2(x + v * dt, v)


func _yaw(v: Vector3) -> float:
	return atan2(-v.x, -v.z)


static func _dir(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


# ---- the solve

func _solve(sk: Skeleton3D, dt: float, t: SlashSettings) -> void:
	runs += 1
	var pv := hinge.get_parent() as Node3D   # ModelPivot
	var player := pv.get_parent() as Node3D if pv != null else null

	# swing let go: hand the held facing over to the pivot (the feet stay where they are)
	if _hold_was and not swinging and pv != null and player is Player:
		pv.rotation.y = wrapf(pv.rotation.y + root_yaw * w, -PI, PI)
		(player as Player).facing = pv.rotation.y
		_total -= root_yaw
		_total_prev = _total
		root_yaw = 0.0
		_root_yaw_v = 0.0
		hold = false
	_hold_was = hold and swinging

	# skeleton space, ground, spring speed
	var B := sk.global_transform
	var Bo := B.basis.orthonormalized()
	var Bi := Bo.inverse()
	var up_s := (Bi * Vector3.UP).normalized()
	var pivot_yaw := _yaw(Bo * Vector3.FORWARD)
	var origin := Vector3(B.origin.x, 0.0, B.origin.z)
	var ground := player.global_position.y if player != null else 0.0
	var lag := maxf(t.follow_lag, 0.012)
	var z := t.settle
	var om := 2.0 * maxf(z, 0.3) / lag

	# natural feet (the animation, before the body moves)
	var nat_pre: Array[Vector3] = [_wp(sk, B, "Foot.L"), _wp(sk, B, "Foot.R")]
	_measure_legs(sk, B, ground)

	# root offset. in the stance the feet decide where the hips go
	# the stance also carries the recovery: front foot steps back under him, then the animation
	var still := _move() < 0.1
	var lunging := swinging and stance_on and w > 0.5 and still
	var recovering := _stance and not swinging and still and not _stance_settled
	var stance_now := lunging or recovering
	if stance_now:
		var prev := root_off
		root_off = _stance_plan(origin, nat_pre, dt, t)
		_root_off_v = (root_off - prev) / maxf(dt, 1e-4)
	else:
		if _stance:
			_end_stance()
		var ro := _vspring(root_off, _root_off_v, root_target, om * 1.5, maxf(z, 0.6), dt)
		root_off = ro[0]
		_root_off_v = ro[1]

	# hips drop (low cuts, deep lunges)
	var deep := maxf(t.lunge_depth, drop_target + stance_drop)
	var stance_want := minf(maxf(drop_target, _stance_drop) + stance_drop, deep)
	var swing_want := stance_want if stance_now else drop_target + stance_drop
	var drop_want := swing_want if swinging else 0.0
	var dr := _spring(drop, _drop_v, drop_want, om * (2.0 if stance_now else 1.0), 0.8, dt)
	drop = dr.x
	_drop_v = dr.y
	if stance_now and drop < _stance_floor + stance_drop * 0.5:
		drop = _stance_floor + stance_drop * 0.5   # never stand taller than the legs allow
		_drop_v = maxf(_drop_v, 0.0)

	# body turn, right side toward the tip
	var body_c := origin + root_off * w
	var to_tip := Vector3(tip_target.x - body_c.x, 0.0, tip_target.z - body_c.z)
	if swinging and to_tip.length() > 0.08:
		var want := wrapf(_yaw(to_tip) + BODY_OFF * (1.0 - 0.45 * grip) - pivot_yaw, -PI, PI)
		if not _have_total:
			_total = want
			_total_prev = want
			_have_total = true
		_total = _total_prev + wrapf(want - _total_prev, -PI, PI)
	var yaw_vel := (_total - _total_prev) / maxf(dt, 1e-4)
	_total_prev = _total

	# waist first: the feet only turn for whatever the waist cant twist
	var waist_max := deg_to_rad(t.waist_turn)
	var root_goal := _total - clampf(_total - root_yaw, -waist_max, waist_max) if swinging else root_yaw
	var ry := _spring(root_yaw, _root_yaw_v, root_goal, om * 0.45, z, dt)
	root_yaw = ry.x
	_root_yaw_v = ry.y

	# waist twist spring, the chest leads the cut
	var lead := clampf(yaw_vel * 0.05, -0.5, 0.5) * t.body_twist if swinging else 0.0
	var tw_t := clampf(_total - root_yaw + lead, -waist_max, waist_max) * t.body_twist if swinging else 0.0
	var tw := _spring(twist, _twist_v, tw_t, om * 1.6, z, dt)
	twist = tw.x
	_twist_v = tw.y

	# root bone: turn, step, drop, hop
	var ri := bones.get("Root", -1) as int
	if ri >= 0:
		var rg := sk.get_bone_global_pose(ri)
		var q := Quaternion(up_s, root_yaw * w)
		sk.set_bone_pose_rotation(ri, (q * rg.basis.get_rotation_quaternion()).normalized())
		var lift := hop * w - drop * w
		var sy := maxf(B.basis.get_scale().y, 1e-3)
		sk.set_bone_pose_position(ri, rg.origin + Bi * (root_off * w) + up_s * lift / sy)

	# waist twist so he leans into the cut
	var tw_now := twist * w
	last_twist = tw_now
	_rot(sk, "Hips", Quaternion(up_s, tw_now * 0.22))
	_rot(sk, "Spine", Quaternion(up_s, tw_now * 0.33))
	_rot(sk, "Chest", Quaternion(up_s, tw_now * 0.45))

	# spine leans forward to reach far, bends down for low cuts
	var chest_yaw := pivot_yaw + root_yaw * w + tw_now
	var fwd := _dir(chest_yaw)
	var right := fwd.cross(Vector3.UP).normalized()
	var reach := Vector3(tip_target.x - body_c.x, 0, tip_target.z - body_c.z).length()
	var tip_h := tip_target.y - ground
	var far_lean := 0.34 * smoothstep(1.1, 1.85, reach)
	var crouch_k := clampf(drop_target / maxf(t.crouch, 0.01), 0.0, 1.0)
	var low_cut_lean := 0.35 * crouch_k * (1.0 - smoothstep(0.6, 1.2, reach))
	var low_tip_lean := 0.22 * (1.0 - smoothstep(0.35, 0.9, tip_h))

	# close cut: no bending over it, he arches back from the waist to make room instead
	close_k = (1.0 - smoothstep(0.7, 1.3, reach)) * t.arm_pull_in if swinging else 0.0
	var bend := (low_cut_lean + low_tip_lean) * (1.0 - close_k)
	var lean_back := deg_to_rad(t.waist_lean_back) * close_k
	var lean_t := (far_lean + bend - lean_back) if swinging else 0.0
	lean = lerpf(lean, lean_t, 1.0 - exp(-dt * om))
	_rot(sk, "Spine", Quaternion((Bi * right).normalized(), -lean * 0.6 * w))
	_rot(sk, "Chest", Quaternion((Bi * right).normalized(), -lean * 0.4 * w))

	# stagger: blade bounced off junk, side to side wobble + lean back
	if stagger > 0.001:
		_stagger_t += dt
		var fwd_s := (Bi * fwd).normalized()
		var right_b := (Bi * right).normalized()
		var wob := sin(_stagger_t * 24.0) * 0.2 * stagger
		_rot(sk, "Spine", Quaternion(fwd_s, wob * 0.5))
		_rot(sk, "Chest", Quaternion(fwd_s, wob * 0.6))
		_rot(sk, "Spine", Quaternion(right_b, 0.16 * stagger))
		_rot(sk, "Head", Quaternion(fwd_s, -wob * 1.1))
	else:
		_stagger_t = 0.0

	# head looks at the tip, left arm counter-swings
	if bones.get("Head", -1) >= 0:
		var hg := sk.get_bone_global_pose(bones["Head"])
		var cur_head := _yaw(Bo * (hg.basis * Vector3.FORWARD))
		var head_want := _yaw(Vector3(tip_target.x - B.origin.x, 0, tip_target.z - B.origin.z))
		var look := clampf(wrapf(head_want - cur_head, -PI, PI), -1.0, 1.0) * w * (1.0 if swinging else 0.5)
		last_look = look
		_rot(sk, "Neck", Quaternion(up_s, look * 0.4))
		_rot(sk, "Head", Quaternion(up_s, look * 0.6))
	_rot(sk, "UpperArm.L", Quaternion(up_s, -clampf(tw_now, -1.0, 1.0) * 0.5))

	# feet: pelvis drop first (hips go as low as the planted feet need), then the leg ik
	if stance_now:
		_pelvis_drop(sk, B, up_s, nat_pre)
	_legs(sk, B, Bo, nat_pre, fwd, dt, stance_now)

	# sword arm ik, blade tip on the target
	_arm(sk, B, Bo, Bi, right, t)

	# off hand on the grip (wide cuts)
	grip = move_toward(grip, clampf(grip_target, 0.0, 1.0) if swinging else 0.0, dt * 7.0)
	if grip > 0.01:
		_off_hand(sk, B, Bo, right)

	# cloth follow-through (hood tip, flap, sash)
	var c := _spring(cloth, _cloth_v, clampf(-yaw_vel * 0.09, -0.9, 0.9) * t.cloth_lag, 11.0, 0.25, dt)
	cloth = c.x
	_cloth_v = c.y
	var right_s := (Bi * right).normalized()
	for b in [["HoodTip", 1.0], ["Flap", 0.8], ["SashTail", 1.2]]:
		var k: float = b[1]
		_rot(sk, b[0], Quaternion(up_s, cloth * k * w))
		_rot(sk, b[0], Quaternion(right_s, -absf(cloth) * 0.6 * k * w))


func _vspring(x: Vector3, v: Vector3, target: Vector3, om: float, z: float, dt: float) -> Array:
	v += (om * om * (target - x) - 2.0 * z * om * v) * dt
	return [x + v * dt, v]


# ---- sword arm

func _arm(sk: Skeleton3D, B: Transform3D, Bo: Basis, Bi: Basis, right: Vector3, t: SlashSettings) -> void:
	var iu: int = bones["UpperArm.R"]
	var il: int = bones["LowerArm.R"]
	var ih: int = bones["Hand.R"]
	var isk: int = bones["WeaponSocket.R"]
	var q_u := sk.get_bone_pose_rotation(iu)
	var q_l := sk.get_bone_pose_rotation(il)
	var q_h := sk.get_bone_pose_rotation(ih)

	# shoulder, elbow, hand in world
	var S := B * sk.get_bone_global_pose(iu).origin
	var E := B * sk.get_bone_global_pose(il).origin
	var Hc := B * sk.get_bone_global_pose(ih).origin
	var l1 := S.distance_to(E)
	var l2 := E.distance_to(Hc)
	var sc := B.basis.get_scale().x

	# blade + edge in hand space, the way the blade should point
	var T := tip_target
	var blade: float = hinge.get("blade_len")
	var sock := sk.get_bone_pose(isk)
	var a_h := (sock.basis * sword_axis_socket).normalized()
	var e_h := (sock.basis * edge_axis_socket)
	e_h = (e_h - a_h * e_h.dot(a_h)).normalized()
	var tip_local := sock.origin + a_h * blade   # the tip in hand space
	var tan := tip_tan.normalized() if tip_tan.length() > 1e-3 else right
	var r := T - S
	var out := r.normalized() if r.length() > 1e-3 else _dir(0.0)
	var b := (out + tan * (t.blade_lean + lean_extra)).normalized()
	var M := Basis()
	var H := Vector3.ZERO
	var lmax := (l1 + l2) * 0.995

	# close cut: pull the arm in. pick a hand spot down at the chest / hip and point the blade
	# from there to the tip, so the tip still lands on the line without stepping back
	var grip_len := (tip_local * sc).length()
	var near_k := 1.0 - smoothstep(grip_len * 0.95, grip_len * 1.3, S.distance_to(T))
	arm_pull = clampf(t.arm_pull_in * near_k, 0.0, 1.0) if swinging else 0.0
	var fwd_flat := _flat(T - S).normalized() if _flat(T - S).length() > 1e-3 else _dir(0.0)
	if arm_pull > 0.01:
		var hand_pref := S + Vector3.DOWN * 0.3 + fwd_flat * 0.12 - right * 0.04
		var hand_in := _hand_on_sphere(S, lmax, T, grip_len, hand_pref)
		var b_in := (T - hand_in).normalized()
		b = b.slerp(b_in, arm_pull)
		out = out.slerp(b_in, arm_pull)

	# lean the blade toward the straight shoulder -> tip line until the hand is in reach
	for i in 5:
		var bi := b.slerp(out, float(i) / 4.0) if i > 0 else b
		M = _hand_basis(bi, tan, a_h, e_h)
		if absf(roll) > 1e-3:
			M = Basis(bi, roll) * M   # wrist rolls the blade over about its own axis
		H = T - M * tip_local * sc
		if S.distance_to(H) <= lmax:
			break
	if S.distance_to(H) > lmax:
		H = S + (H - S).normalized() * lmax
	var lmin := absf(l1 - l2) + 0.02
	if S.distance_to(H) < lmin:
		H = S + ((H - S).normalized() if (H - S).length() > 1e-4 else Vector3.DOWN) * lmin

	# two-bone ik, the elbow sits down and out to the right
	var pole := S + (Vector3.DOWN * 0.7 + right * 0.5 - _flat(r).normalized() * 0.1).normalized()

	# pulled in, the elbow tucks out and back instead
	var pole_in := S + (Vector3.DOWN * 0.5 + right * 0.7 - fwd_flat * 0.4).normalized()
	pole = pole.lerp(pole_in, arm_pull)
	elbow_bend = S.distance_to(H) / maxf(l1 + l2, 0.01)
	var E2 := _knee(S, H, l1, l2, pole)
	_aim_world(sk, Bo, iu, E - S, E2 - S)
	var Hn := B * sk.get_bone_global_pose(ih).origin
	var En := B * sk.get_bone_global_pose(il).origin
	_aim_world(sk, Bo, il, Hn - En, H - En)

	# the wrist: blade along b, glowing edge facing the cut
	var pi := sk.get_bone_parent(ih)
	var pg := sk.get_bone_global_pose(pi).basis.orthonormalized()
	var g := (Bi * M).orthonormalized()
	sk.set_bone_pose_rotation(ih, (pg.inverse() * g).get_rotation_quaternion())

	# ik stiffness / swing weight, blend with the animated arm
	var k := clampf(t.ik_stiffness * w, 0.0, 1.0)
	if k < 0.999:
		sk.set_bone_pose_rotation(iu, q_u.slerp(sk.get_bone_pose_rotation(iu), k))
		sk.set_bone_pose_rotation(il, q_l.slerp(sk.get_bone_pose_rotation(il), k))
		sk.set_bone_pose_rotation(ih, q_h.slerp(sk.get_bone_pose_rotation(ih), k))


# hand spot for a pulled-in arm: on the sphere |H - T| = blade (so the tip lands on T),
# inside the arm's reach from the shoulder, as close as it gets to `pref`
func _hand_on_sphere(S: Vector3, reach: float, T: Vector3, blade: float, pref: Vector3) -> Vector3:
	var to_pref := pref - T
	if to_pref.length() < 1e-4:
		to_pref = S - T
	var h0 := T + to_pref.normalized() * blade
	if h0.distance_to(S) <= reach:
		return h0

	# where the blade sphere and the arm sphere meet (a circle), take its point nearest pref
	var d := S.distance_to(T)
	if d < 1e-4:
		return h0
	var n := (S - T) / d
	if d > blade + reach or d < absf(blade - reach):
		return T + n * blade   # can't meet, get as close to the shoulder as the blade allows

	var a := (blade * blade - reach * reach + d * d) / (2.0 * d)
	var rc := sqrt(maxf(0.0, blade * blade - a * a))
	var c := T + n * a
	var u := pref - c
	u -= n * u.dot(n)
	if u.length() < 1e-4:
		u = n.cross(Vector3.UP)
	return c + u.normalized() * rc


# world basis of the sword hand: blade (a_h) along b, edge (e_h) facing the way the tip moves
func _hand_basis(b: Vector3, tan: Vector3, a_h: Vector3, e_h: Vector3) -> Basis:
	var e := tan - b * tan.dot(b)
	if e.length() < 1e-3:
		e = Vector3.DOWN - b * b.y
		if e.length() < 1e-3:
			e = b.cross(Vector3.RIGHT)
	e = e.normalized()
	var fw := Basis(b, e, b.cross(e))
	var fh := Basis(a_h, e_h, a_h.cross(e_h))
	return fw * fh.transposed()


# two-bone ik: middle joint for a chain from A (l1, l2) reaching T, bending toward pole
static func _knee(A: Vector3, T: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var at := T - A
	var d := clampf(at.length(), absf(l1 - l2) + 1e-4, l1 + l2 - 1e-4)
	var n := at.normalized() if at.length() > 1e-5 else Vector3.DOWN
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)

	# bend direction, square to the reach line
	var p := pole - A
	var u := p - n * p.dot(n)
	if u.length() < 1e-4:
		u = n.cross(Vector3.RIGHT)
		if u.length() < 1e-4:
			u = n.cross(Vector3.FORWARD)
	u = u.normalized()
	return A + n * (l1 * cos_a) + u * (l1 * sqrt(maxf(0.0, 1.0 - cos_a * cos_a)))


# ---- feet

func _legs(sk: Skeleton3D, B: Transform3D, Bo: Basis, nat_pre: Array[Vector3], fwd: Vector3, dt: float,
		stance := false) -> void:
	var pin := w * (1.0 - clampf(_move() * 3.0, 0.0, 1.0))
	var names := [["UpperLeg.L", "LowerLeg.L", "Foot.L"], ["UpperLeg.R", "LowerLeg.R", "Foot.R"]]
	var other_stepping := [false, false]
	for i in 2:
		other_stepping[i] = feet[1 - i].get("t", 1.0) < 1.0

	for i in 2:
		var nm: Array = names[i]
		var iu: int = bones[nm[0]]
		var il: int = bones[nm[1]]
		var iff: int = bones[nm[2]]
		if iu < 0 or il < 0 or iff < 0:
			continue

		# leg in world
		var f: Dictionary = feet[i]
		var hip := B * sk.get_bone_global_pose(iu).origin
		var K := B * sk.get_bone_global_pose(il).origin
		var N := B * sk.get_bone_global_pose(iff).origin     # natural spot after the body moved
		var foot_basis := sk.get_bone_global_pose(iff).basis
		var l1 := hip.distance_to(K)
		var l2 := K.distance_to(N)
		var nflat := Vector3(N.x, 0.0, N.z)

		# not pinned: the foot just goes where the animation puts it
		if pin < 0.5 or not f.get("planted", false):
			f["plant"] = nflat
			f["planted"] = true
			f["t"] = 1.0
			f["slide0"] = nflat
		var plant: Vector3 = f["plant"]
		var st: float = f.get("t", 1.0)
		var y := nat_pre[i].y
		var lift := 0.0

		# mid step
		if st < 1.0:
			var dur: float = f.get("dur", step_time)
			st = minf(1.0, st + dt / maxf(dur, 0.02))
			f["t"] = st
			var e := st * st * (3.0 - 2.0 * st)
			var to: Vector3 = nflat   # land where the body now wants the foot
			if stance:
				to = f.get("to", nflat)   # the lunge's target
			var from: Vector3 = f.get("from", plant)
			plant = from.lerp(to, e)
			lift = float(f.get("lift", step_lift)) * sin(PI * st)
			if st >= 1.0:
				plant = to
				f["slide0"] = to
			f["plant"] = plant

		# old stepping (outside the stance): step when the body moved too far
		elif not stance:
			var stretched := Vector3(plant.x, y, plant.z).distance_to(hip) > (l1 + l2) * 0.97
			var need := plant.distance_to(nflat) > step_dist
			var far_off := plant.distance_to(nflat) > step_dist * 2.0
			# a leg about to over-stretch steps at once, even with the other foot in the air
			if pin > 0.5 and (stretched or (need and (not other_stepping[i] or far_off))):
				f["from"] = plant
				f["t"] = 0.0
				f["dur"] = step_time
				f["lift"] = step_lift
				f.erase("to")
				other_stepping[1 - i] = true
				steps_taken += 1

		# leg ik onto the plant
		var target := Vector3(plant.x, y + lift + hop * w * 0.7, plant.z)
		target = N.lerp(target, pin)
		var pole := K + fwd * 0.5
		var K2 := _knee(hip, target, l1, l2, pole)
		_aim_world(sk, Bo, iu, K - hip, K2 - hip)
		var Nn := B * sk.get_bone_global_pose(iff).origin
		var Kn := B * sk.get_bone_global_pose(il).origin
		_aim_world(sk, Bo, il, Nn - Kn, target - Kn)

		# keep the foot's own orientation (flat on the ground)
		var pg := sk.get_bone_global_pose(sk.get_bone_parent(iff)).basis.orthonormalized()
		var foot_q := (pg.inverse() * foot_basis.orthonormalized()).get_rotation_quaternion()
		sk.set_bone_pose_rotation(iff, foot_q)

		# slide check: a planted foot must stay where it was put down
		if pin > 0.99 and f.get("t", 1.0) >= 1.0 and hop < 0.01:
			var actual := B * sk.get_bone_global_pose(iff).origin
			var s0: Vector3 = f.get("slide0", plant)
			var sl_now := Vector2(actual.x - s0.x, actual.z - s0.z).length()
			foot_slide = maxf(foot_slide, sl_now)


# ---- stance (lunge)

func _move() -> float:
	return float(hinge.call("move_amount")) if hinge.has_method("move_amount") else 0.0


# leg length + hip height from the animated pose (for the lunge's hip drop)
func _measure_legs(sk: Skeleton3D, B: Transform3D, ground: float) -> void:
	if (bones.get("UpperLeg.L", -1) < 0 or bones.get("LowerLeg.L", -1) < 0
			or bones.get("Foot.L", -1) < 0):
		return
	var hip := _wp(sk, B, "UpperLeg.L")
	var knee := _wp(sk, B, "LowerLeg.L")
	var foot := _wp(sk, B, "Foot.L")
	_leg_len = hip.distance_to(knee) + knee.distance_to(foot)
	_hip_h = maxf(0.3, hip.y - foot.y)


# farthest the hips can sit from a planted foot (flat, m) with the hips dropped by d
func _hip_reach(d: float) -> float:
	var l := _leg_len * 0.94
	var v := maxf(0.05, _hip_h - d)
	# hip joints sit off the centre and the body turns
	return maxf(0.1, sqrt(maxf(0.0, l * l - v * v)) - hip_joint_room)


# one foot stays planted, the other lunges so the hips land on the body target
# returns the hips' root offset and sets the hip drop the stride needs (_stance_drop)
func _stance_plan(origin: Vector3, nat_pre: Array[Vector3], dt: float, t: SlashSettings) -> Vector3:
	# first frame of the stance: plant both feet where they are
	if not _stance:
		_stance = true
		_stance_settled = false
		anchor = -1
		for i in 2:
			var f: Dictionary = feet[i]
			if not f.get("planted", false):
				f["plant"] = Vector3(nat_pre[i].x, 0.0, nat_pre[i].z)
				f["slide0"] = f["plant"]
				f["planted"] = true
				f["t"] = 1.0
		# the feet's natural middle (no body offset)
		_start_mid = Vector3((nat_pre[0].x + nat_pre[1].x) * 0.5, 0.0,
				(nat_pre[0].z + nat_pre[1].z) * 0.5)

	# where the hips should be + which foot stays planted
	var C := _start_mid + root_target          # world flat
	var p0: Vector3 = feet[0]["plant"]
	var p1: Vector3 = feet[1]["plant"]
	var stepping: bool = feet[0].get("t", 1.0) < 1.0 or feet[1].get("t", 1.0) < 1.0
	var max_d := minf(t.max_stride * 0.5, _hip_reach(t.lunge_depth))   # hips <-> planted foot
	if anchor < 0:
		var m := C - (p0 + p1) * 0.5
		if m.length() < 0.1:
			_stance_drop = 0.0
			return (p0 + p1) * 0.5 - _start_mid
		# the foot behind the move stays planted, the other one lunges
		anchor = 0 if (p0 - (p0 + p1) * 0.5).dot(m) < (p1 - (p0 + p1) * 0.5).dot(m) else 1
	var a: Dictionary = feet[anchor]
	var l: Dictionary = feet[1 - anchor]
	var A: Vector3 = a["plant"]
	var v := C - A

	# walk: only when even the longest lunge can't reach (arm + lean cover walk_margin)
	# backing off a line too close for the blade is a quick retreat step instead
	var tip_flat := Vector3(tip_target.x - origin.x, 0.0, tip_target.z - origin.z)
	var away := root_target.dot(tip_flat) < -0.01 and root_target.length() < 0.4   # backing off is always a short move
	# going forward its a long ninja step: the back foot slides up WHILE the front foot lunges out
	var need_more := v.length() > max_d + (retreat_margin if away else slide_margin)
	var back_free: bool = a.get("t", 1.0) >= 1.0
	if need_more and back_free and (not stepping or not away):
		a["from"] = A
		a["to"] = C - v.normalized() * max_d * 0.85
		a["t"] = 0.0
		a["dur"] = step_time if away else step_time * 1.3
		a["lift"] = step_lift if away else 0.015   # forward its a low slide, not a lifted step
		if away:
			walk_steps += 1
		else:
			slide_steps += 1
		steps_taken += 1
		stepping = true
	if a.get("t", 1.0) < 1.0:
		var a_from: Vector3 = a.get("from", A)
		# a step started by the old stepping has no target, it lands in place
		var a_to: Vector3 = a.get("to", A)
		A = a_from.lerp(a_to, smoothstep(0.0, 1.0, float(a.get("t", 1.0))))
		v = C - A

	# lunge step, front foot reaches out here (hips halfway between the feet)
	var L := A + v.limit_length(max_d) * 2.0
	var cur: Vector3 = l["plant"]
	if l.get("t", 1.0) < 1.0:
		# in the air: follow the target, no faster than a foot can travel (no landing jumps)
		var to_now: Vector3 = l.get("to", L)
		l["to"] = to_now + (L - to_now).limit_length(lunge_foot_speed * dt)
	elif cur.distance_to(L) > 0.16 and a.get("t", 1.0) >= 1.0:
		var sl_len := cur.distance_to(L)
		l["from"] = cur
		l["to"] = L
		l["t"] = 0.0
		l["dur"] = clampf(0.07 + sl_len * 0.06, 0.08, 0.15)   # a long lunge is still quick
		l["lift"] = clampf(0.05 + sl_len * 0.05, 0.05, 0.12)
		lunge_steps += 1
		steps_taken += 1

	# hips sit between the planted foot and the lunging foot now (weight shifts with it)
	var lead_now: Vector3 = l["plant"]
	if (not swinging and l.get("t", 1.0) >= 1.0 and a.get("t", 1.0) >= 1.0
			and lead_now.distance_to(L) <= 0.16):
		_stance_settled = true   # back under him, the animation takes over
	stride = Vector2(L.x - A.x, L.z - A.z).length()
	max_stride_seen = maxf(max_stride_seen, Vector2(lead_now.x - A.x, lead_now.z - A.z).length())
	var hips := (A + lead_now) * 0.5

	# how high the hips may sit for the stride right now
	var lead_half := Vector2(lead_now.x - A.x, lead_now.z - A.z).length() * 0.5
	var lim0 := _leg_len * 0.94
	var lh := lead_half + hip_joint_room
	var floor_up := sqrt(maxf(0.0, lim0 * lim0 - lh * lh))
	_stance_floor = clampf(_hip_h - floor_up, 0.0, _hip_h * 0.7) if lh < lim0 else _hip_h * 0.7

	# hip drop the stride needs (both legs in reach), plus a little style for long lunges
	var plan_len := Vector2(L.x - A.x, L.z - A.z).length()
	var now_len := Vector2(lead_now.x - A.x, lead_now.z - A.z).length()
	var half := maxf(plan_len, now_len) * 0.5
	var lim := _leg_len * 0.94
	var hh := half + hip_joint_room
	var need := _hip_h - sqrt(maxf(0.0, lim * lim - hh * hh)) if hh < lim else _hip_h * 0.7
	var style := 0.04 * smoothstep(0.3, 1.0, half / maxf(max_d, 0.1))
	_stance_drop = clampf(maxf(0.0, need) + style, 0.0, t.lunge_depth)
	return hips - _start_mid


# ok this keeps the feet planted: lower the root until every planted foot is within 97% of its leg
func _pelvis_drop(sk: Skeleton3D, B: Transform3D, up_s: Vector3, nat_pre: Array[Vector3]) -> void:
	var ri := bones.get("Root", -1) as int
	if ri < 0:
		return
	var extra := 0.0
	var names := [["UpperLeg.L", "LowerLeg.L", "Foot.L"], ["UpperLeg.R", "LowerLeg.R", "Foot.R"]]

	# how much each planted leg is short
	for i in 2:
		var f: Dictionary = feet[i]
		if not f.get("planted", false):
			continue
		var hip := _wp(sk, B, names[i][0])
		var knee := _wp(sk, B, names[i][1])
		var foot := _wp(sk, B, names[i][2])
		var l := (hip.distance_to(knee) + knee.distance_to(foot)) * 0.97
		var plant: Vector3 = f["plant"]
		var fy := nat_pre[i].y   # where the planted foot really is (the leg ik puts it there)
		var hz := Vector2(hip.x - plant.x, hip.z - plant.z).length()
		var vy := hip.y - fy
		if hz >= l:
			extra = maxf(extra, vy - l * 0.35)
		else:
			extra = maxf(extra, vy - sqrt(l * l - hz * hz))

	# push the root down
	extra = clampf(extra, 0.0, 0.35)
	if extra > 0.001:
		var sc := maxf(B.basis.get_scale().y, 1e-3)
		sk.set_bone_pose_position(ri, sk.get_bone_pose_position(ri) - up_s * extra / sc)
	pelvis_extra = extra


func _end_stance() -> void:
	_stance = false
	anchor = -1
	_stance_drop = 0.0
	_stance_floor = 0.0
	for f in feet:
		f.erase("to")


# off hand on the handle just below the sword hand, fades out when the left arm can't reach
func _off_hand(sk: Skeleton3D, B: Transform3D, Bo: Basis, right: Vector3) -> void:
	var iu: int = bones.get("UpperArm.L", -1)
	var il: int = bones.get("LowerArm.L", -1)
	var ih: int = bones.get("Hand.L", -1)
	if iu < 0 or il < 0 or ih < 0:
		return
	var S := B * sk.get_bone_global_pose(iu).origin
	var E := B * sk.get_bone_global_pose(il).origin
	var Hc := B * sk.get_bone_global_pose(ih).origin
	var l1 := S.distance_to(E)
	var l2 := E.distance_to(Hc)

	# grip spot on the handle + how much to reach for it
	var sock := sk.get_bone_global_pose(bones["WeaponSocket.R"])
	var axis := (B.basis * (sock.basis * sword_axis_socket)).normalized()
	var G := last_hand_now(sk, B) - axis * 0.13       # the handle, below the sword hand
	var d := S.distance_to(G) / maxf(l1 + l2, 0.01)
	var k := grip * (1.0 - smoothstep(0.97, 1.15, d))
	if k < 0.01:
		return
	var T := Hc.lerp(G, k)
	if S.distance_to(T) > (l1 + l2) * 0.995:
		T = S + (T - S).normalized() * (l1 + l2) * 0.995

	# two-bone ik, elbow down and out to the left
	var pole := S + (Vector3.DOWN * 0.7 - right * 0.5).normalized()
	var E2 := _knee(S, T, l1, l2, pole)
	_aim_world(sk, Bo, iu, E - S, E2 - S)
	var Hn := B * sk.get_bone_global_pose(ih).origin
	var En := B * sk.get_bone_global_pose(il).origin
	_aim_world(sk, Bo, il, Hn - En, T - En)


func last_hand_now(sk: Skeleton3D, B: Transform3D) -> Vector3:
	return B * sk.get_bone_global_pose(bones["Hand.R"]).origin


# ---- helpers

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _wp(sk: Skeleton3D, B: Transform3D, bone: String) -> Vector3:
	var i: int = bones.get(bone, -1)
	return B * sk.get_bone_global_pose(i).origin if i >= 0 else B.origin


# turn bone i (world terms) so world direction `from` points along `to`
func _aim_world(sk: Skeleton3D, Bo: Basis, i: int, from: Vector3, to: Vector3) -> void:
	if from.length() < 1e-5 or to.length() < 1e-5:
		return
	var Bi := Bo.inverse()
	var a := (Bi * from).normalized()
	var b := (Bi * to).normalized()
	var d := a.dot(b)
	if d > 0.999999:
		return

	# rotation from a to b (half turn needs its own axis)
	var q: Quaternion
	if d < -0.9999:
		var axis := a.cross(Vector3.RIGHT)
		if axis.length() < 1e-3:
			axis = a.cross(Vector3.FORWARD)
		q = Quaternion(axis.normalized(), PI)
	else:
		q = Quaternion(a, b)

	# back into the parent's space
	var g := sk.get_bone_global_pose(i)
	var p := sk.get_bone_parent(i)
	var pg := sk.get_bone_global_pose(p).basis.orthonormalized() if p >= 0 else Basis()
	var nb := Basis(q) * g.basis.orthonormalized()
	sk.set_bone_pose_rotation(i, (pg.inverse() * nb).orthonormalized().get_rotation_quaternion())


func _rot(sk: Skeleton3D, bone: String, q: Quaternion) -> void:
	var i: int = bones.get(bone, -1)
	if i < 0:
		return
	var g := sk.get_bone_global_pose(i)
	var p := sk.get_bone_parent(i)
	var pg := sk.get_bone_global_pose(p) if p >= 0 else Transform3D()
	var nb := Basis(q) * g.basis.orthonormalized()
	var local := (pg.basis.orthonormalized().inverse() * nb).orthonormalized()
	sk.set_bone_pose_rotation(i, local.get_rotation_quaternion())


# tip + hand as posed (world), and the tip error vs the target
func _measure(sk: Skeleton3D) -> void:
	var B := sk.global_transform
	var blade: float = hinge.get("blade_len")
	var sock := sk.get_bone_global_pose(bones["WeaponSocket.R"])
	last_tip = B * (sock * (sword_axis_socket * blade))
	last_hand = B * sk.get_bone_global_pose(bones["Hand.R"]).origin
	has_tip = true
	if swinging and w > 0.99:
		tip_error = Vector2(last_tip.x - tip_target.x, last_tip.z - tip_target.z).length()


# ---- running: keep the tip off the ground

# long blades: if the pose puts the tip below tip_clearance, lift the sword hand (smoothed, no pops)
func _clear_tip(sk: Skeleton3D, delta: float) -> void:
	var blade: float = hinge.get("blade_len")
	var clear: float = hinge.get("tip_clearance")
	var B := sk.global_transform
	var Bi := B.basis.orthonormalized().inverse()

	# ground = the player's feet
	var ground := 0.0
	var p := hinge.get_parent()
	while p != null and not (p is Player):
		p = p.get_parent()
	if p != null:
		ground = (p as Node3D).global_position.y

	# lift until the tip clears (max 4 tries)
	var total := 0.0
	for i in 4:
		var low := _tip_y(sk, B, blade) - ground - clear
		if low >= 0.0:
			break
		var step := clampf(asin(clampf(-low / maxf(blade, 0.1), 0.0, 1.0)) + 0.015, 0.0, 0.6)
		_lift_hand(sk, B, Bi, step)
		total += step

	# rise at once, ease back down
	if total >= tip_lift:
		tip_lift = total
	else:
		var keep := lerpf(tip_lift, total, 1.0 - exp(-12.0 * delta))
		if keep - total > 0.0005:
			_lift_hand(sk, B, Bi, keep - total)
		tip_lift = keep
	min_tip_y = minf(min_tip_y, _tip_y(sk, B, blade) - ground)


func _tip_y(sk: Skeleton3D, B: Transform3D, blade: float) -> float:
	var sock := sk.get_bone_global_pose(bones["WeaponSocket.R"])
	return (B * (sock * (sword_axis_socket * blade))).y


func _lift_hand(sk: Skeleton3D, B: Transform3D, Bi: Basis, angle: float) -> void:
	var sock := sk.get_bone_global_pose(bones["WeaponSocket.R"])
	var d := B.basis * (sock.basis * sword_axis_socket)
	var side := d.cross(Vector3.UP)
	if side.length() < 0.001:
		return
	_rot(sk, "Hand.R", Quaternion((Bi * side.normalized()).normalized(), angle))
