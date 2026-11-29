class_name SwingPose
extends SkeletonModifier3D
## PROCEDURAL FULL-BODY SWING SOLVE on top of Idle / Run (until hand-made swing clips exist).
## Runs after the animation every frame. The Slasher feeds a blade TIP TARGET (world) moving along.
## The drawn line, its direction, where the body should stand (a step back / lunge), how far to drop.
## The hips and a hop. This node makes HINGE's KAGE blade tip land on that target:
## 1. ROOT (the Root bone): the whole body steps toward the planned offset, yaws to face the cut.
## (right side toward it), drops for low cuts / deep lunges, hops on big sweeps. Springs with.
## Follow_lag and settle (overshoot), so it moves like a body, not a camera.
## 2. WAIST: hips, spine and chest twist the rest of the way toward the tip, the chest LEADS along.
## The cut; the spine leans forward to reach far and bends down for low cuts.
## 3. HEAD looks at the tip; the LEFT ARM counter-swings for balance.
## 4. SWORD ARM: an analytic two-bone IK (upper arm, forearm) puts the HAND where the blade must.
## Start, and the wrist is turned so the blade points from the shoulder out to the tip (tilted.
## Along the line by blade_lean) with the glowing edge facing the way it moves. The tip lands on.
## The target exactly whenever it is in reach (the step / lunge makes sure it is).
## 5. FEET: each foot is PINNED to the ground where it stands (two-bone leg IK, the knee bends).
## STANCE (mode A swings, step 2F): ONE foot stays planted (the one behind the move) and the other.
## Takes ONE long LUNGE stride (up to max_stride) so the hips land where the Slasher wants the.
## Body; the hips drop as far as the legs need for that stride (plus a little style, up to.
## Lunge_depth). Only a body target beyond the longest lunge makes the planted foot step too (a.
## Walk). Outside a mode A swing (dash, running) feet step when the body moved too far (old way).
## 4b. OFF HAND: on wide cuts the left hand joins the grip (two-bone IK onto the handle, released for.
## The follow-through); the wrist rolls the blade over at the end (roll) and the blade trails the.
## Hand early in the cut and snaps ahead late (lean_extra). Both are fed by the Slasher.
## 6. HoodTip, Flap and SashTail trail behind the turn (follow-through), then everything settles.
## Godot 4.7 has TwoBoneIK3D, but the target here is the BLADE TIP (not the wrist) and the feet need.
## Planting / stepping, so the solve is one analytic pass in this node (deterministic, tested).
## Hinge_model.gd forwards drive_swing() here. All tuning is in settings/slash.tres.

var hinge: Node   ## Hinge_model.gd (blade_len, tip_clearance, move_amount).
var ok := false
var runs := 0     ## How many frames it changed the pose (tests).
var sword_axis_socket := Vector3.UP
var edge_axis_socket := Vector3.LEFT   ## Where the glowing edge faces, in WeaponSocket.R space.
var bones := {}

# ---- inputs (drive())
var swinging := false
var hold := false                 ## Mode A: the body's facing is held during the swing, handed over after.
var tip_target := Vector3.ZERO    ## World.
var tip_tan := Vector3.ZERO       ## World, flat (direction the tip moves).
var root_target := Vector3.ZERO   ## World flat offset of the body (step back / lunge).
var drop_target := 0.0            ## Hips drop (m).
var hop := 0.0                    ## Hop height now (m).
var tune: SlashSettings
var stance_on := false            ## Mode A: plant one foot, lunge with the other (the Slasher's hold).
var roll := 0.0                   ## Wrist roll of the blade about its own axis (rad), set by the Slasher.
var lean_extra := 0.0             ## Added to blade_lean: below 0 the blade trails, above 0 it snaps ahead.
var grip_target := 0.0            ## 0..1: the off hand joins the grip (wide cuts).

# ---- state
var w := 0.0                      ## 0 = pure animation .. 1 = full solve.
var root_off := Vector3.ZERO      ## Applied (spring) body offset, world flat.
var _root_off_v := Vector3.ZERO
var drop := 0.0
var _drop_v := 0.0
var root_yaw := 0.0               ## Whole-body turn on top of ModelPivot (rad).
var _root_yaw_v := 0.0
var twist := 0.0                  ## Waist twist on top of the root turn (rad).
var _twist_v := 0.0
var _total := 0.0                 ## Unwrapped yaw the chest wants (relative to the pivot).
var _total_prev := 0.0
var _have_total := false
var cloth := 0.0
var _cloth_v := 0.0
var lean := 0.0
var _hold_was := false
var stagger := 0.0                ## 0..1: the clang stun's wobble (Slasher sets it while Hinge is stunned).
var _stagger_t := 0.0

# ---- outputs (tests, Slasher)
var last_tip := Vector3.ZERO      ## The KAGE tip as posed this frame (world).
var last_hand := Vector3.ZERO     ## The sword hand (world).
var has_tip := false
var tip_error := 0.0              ## Flat distance tip to target this frame (m, while solving).
var last_twist := 0.0             ## Chest twist applied last frame (rad).
var last_look := 0.0              ## Head turn applied last frame (rad).
var tip_lift := 0.0               ## Hand lift that keeps a long blade's tip off the ground (running).
var min_tip_y := 99.0             ## Lowest tip height seen (m, tests).
var steps_taken := 0
var foot_slide := 0.0             ## Largest slide of a PLANTED foot since the last reset (m, tests).
var feet := [{}, {}]              ## Per foot: plant, planted, t, from, to.
var grip := 0.0                   ## Off-hand grip weight applied (0..1).
var stride := 0.0                 ## Planted foot to lunging foot distance now (m, tests).
var max_stride_seen := 0.0        ## Longest stance seen since the last reset (m, tests).
var walk_steps := 0               ## Steps of the PLANTED foot (only when a lunge cannot reach).
var lunge_steps := 0              ## Lunge strides of the front foot.
var anchor := -1                  ## The planted foot in the stance (0 = left, 1 = right, -1 none).
var _stance := false
var _start_mid := Vector3.ZERO
var _leg_len := 0.85
var _hip_h := 0.85
var _stance_drop := 0.0           ## The hip drop the planned stride needs (m).
var _stance_floor := 0.0          ## The hips may never sit higher than this drop allows for the stride NOW.
var pelvis_extra := 0.0           ## Extra hip drop this frame so no planted foot is out of reach (m, tests).
var _stance_settled := false      ## After the swing: the feet are back under him, the animation takes over.

const BODY_OFF := 0.6             ## The body faces this far (rad) left of the blade: a right-hand cut.
const STEP_DIST := 0.2            ## A planted foot steps when its natural spot is this far away (m).
const STEP_TIME := 0.11           ## One step (s).
const STEP_LIFT := 0.07           ## Foot lift during a step (m).
const STANCE_DROP := 0.06         ## A fighting stance: the hips sit this much lower during a swing (knees soft).
const HIP_JOINT_ROOM := 0.09      ## Room for the hip joints sitting off the body centre and the body's turn (m).
const LUNGE_FOOT_SPEED := 9.0     ## A lunging foot's landing spot moves at most this fast while it is in the air (m/s).
const WALK_MARGIN := 0.2         ## The planted foot only steps when the body target is this far past the longest lunge (m).
const RETREAT_MARGIN := 0.05      ## Backing away (close lines): the back foot steps as soon as the lunge is not enough.


func setup(sk: Skeleton3D, sword_axis: Vector3, edge_axis := Vector3.LEFT) -> void:
	for n in ["Root", "Hips", "Spine", "Chest", "Neck", "Head", "HoodTip", "Flap", "SashTail", "Shoulder.R",
			"UpperArm.R", "LowerArm.R", "Hand.R", "WeaponSocket.R", "UpperArm.L", "LowerArm.L", "Hand.L",
			"UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R"]:
		bones[n] = sk.find_bone(n)
	ok = bones["Chest"] >= 0 and bones["UpperArm.R"] >= 0 and bones["Hand.R"] >= 0 and bones["WeaponSocket.R"] >= 0
	sword_axis_socket = sword_axis.normalized() if sword_axis.length() > 0.0 else Vector3.UP
	var e := edge_axis - sword_axis_socket * edge_axis.dot(sword_axis_socket)
	edge_axis_socket = e.normalized() if e.length() > 1e-3 else sword_axis_socket.cross(Vector3.FORWARD).normalized()
	for f in feet:
		f["planted"] = false


## The Slasher's per-frame order (through hinge_model.drive_swing).
func drive(on: bool, tip_w: Vector3, tan: Vector3, off: Vector3, drop_m: float, hop_m: float, hold_body: bool, t: SlashSettings) -> void:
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


func _process_modification_with_delta(delta: float) -> void:
	if not ok or hinge == null:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	var t := tune if tune != null else SlashSettings.new()
	var rate := 14.0 if swinging else maxf(1.5, t.body_speed / 6.0)
	w = move_toward(w, 1.0 if swinging else 0.0, delta * rate)
	hinge.set("swing_w", w)
	hinge.set("swing_active", swinging)
	hinge.set("swing_hold", hold and (swinging or w > 0.0))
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


# ------------------------------------------------------------------ the solve

func _solve(sk: Skeleton3D, dt: float, t: SlashSettings) -> void:
	runs += 1
	var pv := hinge.get_parent() as Node3D   # ModelPivot.
	var player := pv.get_parent() as Node3D if pv != null else null
	# Hand the held facing over to the pivot when the swing let us go (the feet stay where they are).
	if _hold_was and not swinging and pv != null and player is Player:
		pv.rotation.y = wrapf(pv.rotation.y + root_yaw * w, -PI, PI)
		(player as Player).facing = pv.rotation.y
		_total -= root_yaw
		_total_prev = _total
		root_yaw = 0.0
		_root_yaw_v = 0.0
		hold = false
	_hold_was = hold and swinging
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
	# ---- natural feet (the animation, before the body moves)
	var nat_pre: Array[Vector3] = [_wp(sk, B, "Foot.L"), _wp(sk, B, "Foot.R")]
	_measure_legs(sk, B, ground)
	# ---- 1. ROOT: offset, drop, hop, yaw. STANCE: the feet decide where the hips go
	# The stance also carries the RECOVERY: after the swing the front foot steps back under him and the.
	# Hips follow, before the animation takes over again (no dragged feet).
	var still := _move() < 0.1
	var stance_now := (swinging and stance_on and w > 0.5 and still) or (_stance and not swinging and still and not _stance_settled)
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
	var drop_want := (minf(maxf(drop_target, _stance_drop) + STANCE_DROP, maxf(t.lunge_depth, drop_target + STANCE_DROP)) if stance_now else drop_target + STANCE_DROP) if swinging else 0.0
	var dr := _spring(drop, _drop_v, drop_want, om * (2.0 if stance_now else 1.0), 0.8, dt)
	drop = dr.x
	_drop_v = dr.y
	if stance_now and drop < _stance_floor + STANCE_DROP * 0.5:
		drop = _stance_floor + STANCE_DROP * 0.5   # Never stand taller than the legs allow (no dragged foot).
		_drop_v = maxf(_drop_v, 0.0)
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
	var ry := _spring(root_yaw, _root_yaw_v, _total if swinging else root_yaw, om * 0.45, z, dt)
	root_yaw = ry.x
	_root_yaw_v = ry.y
	var lead := clampf(yaw_vel * 0.05, -0.5, 0.5) * t.body_twist if swinging else 0.0
	var tw_t := clampf(_total - root_yaw + lead, -1.4, 1.4) * t.body_twist if swinging else 0.0
	var tw := _spring(twist, _twist_v, tw_t, om * 1.6, z, dt)
	twist = tw.x
	_twist_v = tw.y
	var ri := bones.get("Root", -1) as int
	if ri >= 0:
		var rg := sk.get_bone_global_pose(ri)
		var q := Quaternion(up_s, root_yaw * w)
		sk.set_bone_pose_rotation(ri, (q * rg.basis.get_rotation_quaternion()).normalized())
		var lift := hop * w - drop * w
		sk.set_bone_pose_position(ri, rg.origin + Bi * (root_off * w) + up_s * lift / maxf(B.basis.get_scale().y, 1e-3))
	# ---- 2. WAIST: twist (chest leads), lean
	var tw_now := twist * w
	last_twist = tw_now
	_rot(sk, "Hips", Quaternion(up_s, tw_now * 0.22))
	_rot(sk, "Spine", Quaternion(up_s, tw_now * 0.33))
	_rot(sk, "Chest", Quaternion(up_s, tw_now * 0.45))
	var chest_yaw := pivot_yaw + root_yaw * w + tw_now
	var fwd := _dir(chest_yaw)
	var right := fwd.cross(Vector3.UP).normalized()
	var reach := Vector3(tip_target.x - body_c.x, 0, tip_target.z - body_c.z).length()
	var tip_h := tip_target.y - ground
	var lean_t := (0.34 * smoothstep(1.1, 1.85, reach) + 0.35 * clampf(drop_target / maxf(t.crouch, 0.01), 0.0, 1.0) * (1.0 - smoothstep(0.6, 1.2, reach)) + 0.22 * (1.0 - smoothstep(0.35, 0.9, tip_h))) if swinging else 0.0
	lean = lerpf(lean, lean_t, 1.0 - exp(-dt * om))
	_rot(sk, "Spine", Quaternion((Bi * right).normalized(), -lean * 0.6 * w))
	_rot(sk, "Chest", Quaternion((Bi * right).normalized(), -lean * 0.4 * w))
	# ---- 2b. STAGGER (the blade bounced off junk): a side-to-side wobble and a lean back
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
	# ---- 3. HEAD looks at the tip, LEFT ARM counter-swings
	if bones.get("Head", -1) >= 0:
		var hg := sk.get_bone_global_pose(bones["Head"])
		var cur_head := _yaw(Bo * (hg.basis * Vector3.FORWARD))
		var head_want := _yaw(Vector3(tip_target.x - B.origin.x, 0, tip_target.z - B.origin.z))
		var look := clampf(wrapf(head_want - cur_head, -PI, PI), -1.0, 1.0) * w * (1.0 if swinging else 0.5)
		last_look = look
		_rot(sk, "Neck", Quaternion(up_s, look * 0.4))
		_rot(sk, "Head", Quaternion(up_s, look * 0.6))
	_rot(sk, "UpperArm.L", Quaternion(up_s, -clampf(tw_now, -1.0, 1.0) * 0.5))
	# ---- 4. FEET: pinned, stepping (or the stance's lunge). First the PELVIS DROP: lower the hips
	# Exactly as much as the planted feet need, measured from the real hip joints (no dragged foot).
	if stance_now:
		_pelvis_drop(sk, B, up_s, nat_pre)
	_legs(sk, B, Bo, nat_pre, fwd, dt, stance_now)
	# ---- 5. SWORD ARM: blade tip on the target
	_arm(sk, B, Bo, Bi, right, t)
	# ---- 5b. OFF HAND on the grip (wide cuts)
	grip = move_toward(grip, clampf(grip_target, 0.0, 1.0) if swinging else 0.0, dt * 7.0)
	if grip > 0.01:
		_off_hand(sk, B, Bo, right)
	# ---- 6. CLOTH follow-through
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


# ------------------------------------------------------------------ sword arm

func _arm(sk: Skeleton3D, B: Transform3D, Bo: Basis, Bi: Basis, right: Vector3, t: SlashSettings) -> void:
	var iu: int = bones["UpperArm.R"]
	var il: int = bones["LowerArm.R"]
	var ih: int = bones["Hand.R"]
	var isk: int = bones["WeaponSocket.R"]
	var q_u := sk.get_bone_pose_rotation(iu)
	var q_l := sk.get_bone_pose_rotation(il)
	var q_h := sk.get_bone_pose_rotation(ih)
	var S := B * sk.get_bone_global_pose(iu).origin
	var E := B * sk.get_bone_global_pose(il).origin
	var Hc := B * sk.get_bone_global_pose(ih).origin
	var l1 := S.distance_to(E)
	var l2 := E.distance_to(Hc)
	var sc := B.basis.get_scale().x
	var T := tip_target
	var blade: float = hinge.get("blade_len")
	var sock := sk.get_bone_pose(isk)
	var a_h := (sock.basis * sword_axis_socket).normalized()
	var e_h := (sock.basis * edge_axis_socket)
	e_h = (e_h - a_h * e_h.dot(a_h)).normalized()
	var tip_local := sock.origin + a_h * blade   # The tip in hand space.
	var tan := tip_tan.normalized() if tip_tan.length() > 1e-3 else right
	var r := T - S
	var out := r.normalized() if r.length() > 1e-3 else _dir(0.0)
	var b := (out + tan * (t.blade_lean + lean_extra)).normalized()
	var M := Basis()
	var H := Vector3.ZERO
	var lmax := (l1 + l2) * 0.995
	# Lean the blade toward the straight shoulder to tip line until the hand is in reach.
	for i in 5:
		var bi := b.slerp(out, float(i) / 4.0) if i > 0 else b
		M = _hand_basis(bi, tan, a_h, e_h)
		if absf(roll) > 1e-3:
			M = Basis(bi, roll) * M   # The wrist rolls the blade over about its own axis.
		H = T - M * tip_local * sc
		if S.distance_to(H) <= lmax:
			break
	if S.distance_to(H) > lmax:
		H = S + (H - S).normalized() * lmax
	var lmin := absf(l1 - l2) + 0.02
	if S.distance_to(H) < lmin:
		H = S + ((H - S).normalized() if (H - S).length() > 1e-4 else Vector3.DOWN) * lmin
	# Two-bone IK: the elbow sits down and out to the right.
	var pole := S + (Vector3.DOWN * 0.7 + right * 0.5 - _flat(r).normalized() * 0.1).normalized()
	var E2 := _knee(S, H, l1, l2, pole)
	_aim_world(sk, Bo, iu, E - S, E2 - S)
	var Hn := B * sk.get_bone_global_pose(ih).origin
	var En := B * sk.get_bone_global_pose(il).origin
	_aim_world(sk, Bo, il, Hn - En, H - En)
	# The wrist: the blade along b, the glowing edge facing the cut.
	var pi := sk.get_bone_parent(ih)
	var pg := sk.get_bone_global_pose(pi).basis.orthonormalized()
	var g := (Bi * M).orthonormalized()
	sk.set_bone_pose_rotation(ih, (pg.inverse() * g).get_rotation_quaternion())
	# IK stiffness / swing weight: blend with the animated arm.
	var k := clampf(t.ik_stiffness * w, 0.0, 1.0)
	if k < 0.999:
		sk.set_bone_pose_rotation(iu, q_u.slerp(sk.get_bone_pose_rotation(iu), k))
		sk.set_bone_pose_rotation(il, q_l.slerp(sk.get_bone_pose_rotation(il), k))
		sk.set_bone_pose_rotation(ih, q_h.slerp(sk.get_bone_pose_rotation(ih), k))


## World basis of the sword hand so that the blade (hand-space a_h) points along b and the edge.
## (hand-space e_h) faces the way the tip moves.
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


## Two-bone IK: the middle joint for a chain from A (lengths l1, l2) reaching T, bending toward pole.
static func _knee(A: Vector3, T: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var at := T - A
	var d := clampf(at.length(), absf(l1 - l2) + 1e-4, l1 + l2 - 1e-4)
	var n := at.normalized() if at.length() > 1e-5 else Vector3.DOWN
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var p := pole - A
	var u := p - n * p.dot(n)
	if u.length() < 1e-4:
		u = n.cross(Vector3.RIGHT)
		if u.length() < 1e-4:
			u = n.cross(Vector3.FORWARD)
	u = u.normalized()
	return A + n * (l1 * cos_a) + u * (l1 * sqrt(maxf(0.0, 1.0 - cos_a * cos_a)))


# ------------------------------------------------------------------ feet

func _legs(sk: Skeleton3D, B: Transform3D, Bo: Basis, nat_pre: Array[Vector3], fwd: Vector3, dt: float, stance := false) -> void:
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
		var f: Dictionary = feet[i]
		var hip := B * sk.get_bone_global_pose(iu).origin
		var K := B * sk.get_bone_global_pose(il).origin
		var N := B * sk.get_bone_global_pose(iff).origin     # Natural spot after the body moved.
		var foot_basis := sk.get_bone_global_pose(iff).basis
		var l1 := hip.distance_to(K)
		var l2 := K.distance_to(N)
		var nflat := Vector3(N.x, 0.0, N.z)
		if pin < 0.5 or not f.get("planted", false):
			f["plant"] = nflat
			f["planted"] = true
			f["t"] = 1.0
			f["slide0"] = nflat
		var plant: Vector3 = f["plant"]
		var st: float = f.get("t", 1.0)
		var y := nat_pre[i].y
		var lift := 0.0
		if st < 1.0:
			var dur: float = f.get("dur", STEP_TIME)
			st = minf(1.0, st + dt / maxf(dur, 0.02))
			f["t"] = st
			var e := st * st * (3.0 - 2.0 * st)
			var to: Vector3 = nflat   # Land where the body now wants the foot.
			if stance:
				to = f.get("to", nflat)   # The lunge's target.
			var from: Vector3 = f.get("from", plant)
			plant = from.lerp(to, e)
			lift = float(f.get("lift", STEP_LIFT)) * sin(PI * st)
			if st >= 1.0:
				plant = to
				f["slide0"] = to
			f["plant"] = plant
		elif not stance:
			var stretched := Vector3(plant.x, y, plant.z).distance_to(hip) > (l1 + l2) * 0.97
			var need := plant.distance_to(nflat) > STEP_DIST
			# A leg about to be over-stretched steps at once (even with the other foot in the air),.
			# So the planted foot is never dragged.
			if pin > 0.5 and (stretched or (need and (not other_stepping[i] or plant.distance_to(nflat) > STEP_DIST * 2.0))):
				f["from"] = plant
				f["t"] = 0.0
				f["dur"] = STEP_TIME
				f["lift"] = STEP_LIFT
				f.erase("to")
				other_stepping[1 - i] = true
				steps_taken += 1
		var target := Vector3(plant.x, y + lift + hop * w * 0.7, plant.z)
		target = N.lerp(target, pin)
		var pole := K + fwd * 0.5
		var K2 := _knee(hip, target, l1, l2, pole)
		_aim_world(sk, Bo, iu, K - hip, K2 - hip)
		var Nn := B * sk.get_bone_global_pose(iff).origin
		var Kn := B * sk.get_bone_global_pose(il).origin
		_aim_world(sk, Bo, il, Nn - Kn, target - Kn)
		# Keep the foot's own orientation (flat on the ground).
		var pg := sk.get_bone_global_pose(sk.get_bone_parent(iff)).basis.orthonormalized()
		sk.set_bone_pose_rotation(iff, (pg.inverse() * foot_basis.orthonormalized()).get_rotation_quaternion())
		# Slide check: a planted foot must stay where it was put down.
		if pin > 0.99 and f.get("t", 1.0) >= 1.0 and hop < 0.01:
			var actual := B * sk.get_bone_global_pose(iff).origin
			var s0: Vector3 = f.get("slide0", plant)
			var sl_now := Vector2(actual.x - s0.x, actual.z - s0.z).length()
			foot_slide = maxf(foot_slide, sl_now)


# ------------------------------------------------------------------ stance (lunge)

func _move() -> float:
	return float(hinge.call("move_amount")) if hinge.has_method("move_amount") else 0.0


## Leg length and hip height from the animated pose (for the lunge's hip drop).
func _measure_legs(sk: Skeleton3D, B: Transform3D, ground: float) -> void:
	if bones.get("UpperLeg.L", -1) < 0 or bones.get("LowerLeg.L", -1) < 0 or bones.get("Foot.L", -1) < 0:
		return
	var hip := _wp(sk, B, "UpperLeg.L")
	var knee := _wp(sk, B, "LowerLeg.L")
	var foot := _wp(sk, B, "Foot.L")
	_leg_len = hip.distance_to(knee) + knee.distance_to(foot)
	_hip_h = maxf(0.3, hip.y - foot.y)


## The farthest the hips may sit from a planted foot (flat, m) with the hips dropped by `d`.
func _hip_reach(d: float) -> float:
	var l := _leg_len * 0.94
	var v := maxf(0.05, _hip_h - d)
	return maxf(0.1, sqrt(maxf(0.0, l * l - v * v)) - HIP_JOINT_ROOM)   # The hip joints sit off the centre, the body turns.


## The lunge stance: keep one foot planted, put the other where the hips land on the body target.
## (the Slasher's root offset). Returns the root offset (world flat) for the hips. Sets the hip drop.
## The stride needs (_stance_drop). Only a target past the longest lunge moves the planted foot.
func _stance_plan(origin: Vector3, nat_pre: Array[Vector3], dt: float, t: SlashSettings) -> Vector3:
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
		_start_mid = Vector3((nat_pre[0].x + nat_pre[1].x) * 0.5, 0.0, (nat_pre[0].z + nat_pre[1].z) * 0.5)   # The feet's natural middle (no body offset).
	var C := _start_mid + root_target          # Where the body (hips) should be, world flat.
	var p0: Vector3 = feet[0]["plant"]
	var p1: Vector3 = feet[1]["plant"]
	var stepping: bool = feet[0].get("t", 1.0) < 1.0 or feet[1].get("t", 1.0) < 1.0
	var max_d := minf(t.max_stride * 0.5, _hip_reach(t.lunge_depth))   # Hips <-> planted foot.
	if anchor < 0:
		var m := C - (p0 + p1) * 0.5
		if m.length() < 0.1:
			_stance_drop = 0.0
			return (p0 + p1) * 0.5 - _start_mid
		# The planted foot is the one behind the move; the other one lunges.
		anchor = 0 if (p0 - (p0 + p1) * 0.5).dot(m) < (p1 - (p0 + p1) * 0.5).dot(m) else 1
	var a: Dictionary = feet[anchor]
	var l: Dictionary = feet[1 - anchor]
	var A: Vector3 = a["plant"]
	var v := C - A
	# Truly out of reach even with the longest lunge (the arm and a lean cover the first WALK_MARGIN):
	# Only then the planted foot steps too (a walk).
	# Backing away from a line too close for the blade is a quick retreat step (both feet), not a lunge.
	var tip_flat := Vector3(tip_target.x - origin.x, 0.0, tip_target.z - origin.z)
	var away := root_target.dot(tip_flat) < -0.01
	if v.length() > max_d + (RETREAT_MARGIN if away else WALK_MARGIN) and not stepping:
		a["from"] = A
		a["to"] = C - v.normalized() * max_d * 0.85
		a["t"] = 0.0
		a["dur"] = STEP_TIME
		a["lift"] = STEP_LIFT
		walk_steps += 1
		steps_taken += 1
		stepping = true
	if a.get("t", 1.0) < 1.0:
		var a_from: Vector3 = a.get("from", A)
		var a_to: Vector3 = a.get("to", A)   # (a step started by the old stepping has no target: it lands in place).
		A = a_from.lerp(a_to, smoothstep(0.0, 1.0, float(a.get("t", 1.0))))
		v = C - A
	var L := A + v.limit_length(max_d) * 2.0     # The lunging foot: hips halfway between the feet.
	var cur: Vector3 = l["plant"]
	if l.get("t", 1.0) < 1.0:
		# In the air: follow the target, but no faster than a foot can travel (no landing jumps).
		var to_now: Vector3 = l.get("to", L)
		l["to"] = to_now + (L - to_now).limit_length(LUNGE_FOOT_SPEED * dt)
	elif cur.distance_to(L) > 0.16 and a.get("t", 1.0) >= 1.0:
		var sl_len := cur.distance_to(L)
		l["from"] = cur
		l["to"] = L
		l["t"] = 0.0
		l["dur"] = clampf(0.07 + sl_len * 0.06, 0.08, 0.15)       # A long lunge is still quick.
		l["lift"] = clampf(0.05 + sl_len * 0.05, 0.05, 0.12)
		lunge_steps += 1
		steps_taken += 1
	# The hips sit between the planted foot and where the lunging foot is now (weight shifts with it).
	var lead_now: Vector3 = l["plant"]
	if not swinging and l.get("t", 1.0) >= 1.0 and a.get("t", 1.0) >= 1.0 and lead_now.distance_to(L) <= 0.16:
		_stance_settled = true   # Back under him: the animation takes over.
	stride = Vector2(L.x - A.x, L.z - A.z).length()
	max_stride_seen = maxf(max_stride_seen, Vector2(lead_now.x - A.x, lead_now.z - A.z).length())
	var hips := (A + lead_now) * 0.5
	var lead_half := Vector2(lead_now.x - A.x, lead_now.z - A.z).length() * 0.5
	var lim0 := _leg_len * 0.94
	var lh := lead_half + HIP_JOINT_ROOM
	_stance_floor = clampf(_hip_h - sqrt(maxf(0.0, lim0 * lim0 - lh * lh)), 0.0, _hip_h * 0.7) if lh < lim0 else _hip_h * 0.7
	# The hip drop the stride needs (both legs in reach), plus a little style for long lunges.
	var half := maxf(Vector2(L.x - A.x, L.z - A.z).length(), Vector2(lead_now.x - A.x, lead_now.z - A.z).length()) * 0.5
	var lim := _leg_len * 0.94
	var hh := half + HIP_JOINT_ROOM
	var need := _hip_h - sqrt(maxf(0.0, lim * lim - hh * hh)) if hh < lim else _hip_h * 0.7
	_stance_drop = clampf(maxf(0.0, need) + 0.04 * smoothstep(0.3, 1.0, half / maxf(max_d, 0.1)), 0.0, t.lunge_depth)
	return hips - _start_mid


## Lower the Root until every planted foot is within 97 % of its leg's length from its hip joint.
func _pelvis_drop(sk: Skeleton3D, B: Transform3D, up_s: Vector3, nat_pre: Array[Vector3]) -> void:
	var ri := bones.get("Root", -1) as int
	if ri < 0:
		return
	var extra := 0.0
	var names := [["UpperLeg.L", "LowerLeg.L", "Foot.L"], ["UpperLeg.R", "LowerLeg.R", "Foot.R"]]
	for i in 2:
		var f: Dictionary = feet[i]
		if not f.get("planted", false):
			continue
		var hip := _wp(sk, B, names[i][0])
		var knee := _wp(sk, B, names[i][1])
		var foot := _wp(sk, B, names[i][2])
		var l := (hip.distance_to(knee) + knee.distance_to(foot)) * 0.97
		var plant: Vector3 = f["plant"]
		var fy := nat_pre[i].y   # Where the planted foot really is (the leg IK puts it there).
		var hz := Vector2(hip.x - plant.x, hip.z - plant.z).length()
		var vy := hip.y - fy
		if hz >= l:
			extra = maxf(extra, vy - l * 0.35)
		else:
			extra = maxf(extra, vy - sqrt(l * l - hz * hz))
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


## The off hand on the grip, just below the sword hand along the handle (two-bone IK), weighted by.
## Grip and faded out when the left arm cannot reach.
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
	var sock := sk.get_bone_global_pose(bones["WeaponSocket.R"])
	var axis := (B.basis * (sock.basis * sword_axis_socket)).normalized()
	var G := last_hand_now(sk, B) - axis * 0.13       # The handle, below the sword hand.
	var d := S.distance_to(G) / maxf(l1 + l2, 0.01)
	var k := grip * (1.0 - smoothstep(0.97, 1.15, d))
	if k < 0.01:
		return
	var T := Hc.lerp(G, k)
	if S.distance_to(T) > (l1 + l2) * 0.995:
		T = S + (T - S).normalized() * (l1 + l2) * 0.995
	var pole := S + (Vector3.DOWN * 0.7 - right * 0.5).normalized()
	var E2 := _knee(S, T, l1, l2, pole)
	_aim_world(sk, Bo, iu, E - S, E2 - S)
	var Hn := B * sk.get_bone_global_pose(ih).origin
	var En := B * sk.get_bone_global_pose(il).origin
	_aim_world(sk, Bo, il, Hn - En, T - En)


func last_hand_now(sk: Skeleton3D, B: Transform3D) -> Vector3:
	return B * sk.get_bone_global_pose(bones["Hand.R"]).origin


# ------------------------------------------------------------------ helpers

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _wp(sk: Skeleton3D, B: Transform3D, bone: String) -> Vector3:
	var i: int = bones.get(bone, -1)
	return B * sk.get_bone_global_pose(i).origin if i >= 0 else B.origin


## Turn bone i (in world terms) so that world direction `from` points along `to`.
func _aim_world(sk: Skeleton3D, Bo: Basis, i: int, from: Vector3, to: Vector3) -> void:
	if from.length() < 1e-5 or to.length() < 1e-5:
		return
	var Bi := Bo.inverse()
	var a := (Bi * from).normalized()
	var b := (Bi * to).normalized()
	var d := a.dot(b)
	if d > 0.999999:
		return
	var q: Quaternion
	if d < -0.9999:
		var axis := a.cross(Vector3.RIGHT)
		if axis.length() < 1e-3:
			axis = a.cross(Vector3.FORWARD)
		q = Quaternion(axis.normalized(), PI)
	else:
		q = Quaternion(a, b)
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


## The tip and hand as posed (world), and the tip error against the target.
func _measure(sk: Skeleton3D) -> void:
	var B := sk.global_transform
	var blade: float = hinge.get("blade_len")
	var sock := sk.get_bone_global_pose(bones["WeaponSocket.R"])
	last_tip = B * (sock * (sword_axis_socket * blade))
	last_hand = B * sk.get_bone_global_pose(bones["Hand.R"]).origin
	has_tip = true
	if swinging and w > 0.99:
		tip_error = Vector2(last_tip.x - tip_target.x, last_tip.z - tip_target.z).length()


# ------------------------------------------------------------------ running: keep the tip off the ground

## Long blades: if the (animated) pose puts the tip below hinge.tip_clearance, raise the sword hand.
## About the axis that lifts the tip straight up. Smoothed, so it never pops.
func _clear_tip(sk: Skeleton3D, delta: float) -> void:
	var blade: float = hinge.get("blade_len")
	var clear: float = hinge.get("tip_clearance")
	var B := sk.global_transform
	var Bi := B.basis.orthonormalized().inverse()
	var ground := 0.0
	var p := hinge.get_parent()
	while p != null and not (p is Player):
		p = p.get_parent()
	if p != null:
		ground = (p as Node3D).global_position.y
	var total := 0.0
	for i in 4:
		var low := _tip_y(sk, B, blade) - ground - clear
		if low >= 0.0:
			break
		var step := clampf(asin(clampf(-low / maxf(blade, 0.1), 0.0, 1.0)) + 0.015, 0.0, 0.6)
		_lift_hand(sk, B, Bi, step)
		total += step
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
