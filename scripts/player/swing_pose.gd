class_name SwingPose
extends SkeletonModifier3D
## PROCEDURAL FULL-BODY SWING on top of Idle / Run (until hand-made swing clips exist).
## Runs after the animation each frame and bends the pose toward the blade:
##   - hips, waist (Spine) and Chest twist toward the stroke, the chest LEADS the blade,
##   - the right arm and the sword follow through (their own spring, so they lag, then overshoot),
##   - the left arm counter-swings for balance, the head looks along the slash,
##   - HoodTip, Flap and SashTail trail behind with a lag spring (follow-through),
##   - everything overshoots and settles (springs in hinge_model.gd).
## All the numbers that matter are in settings/slash.tres (body_twist, settle, body_speed, cloth_lag).
## Hinge_model.gd owns the springs and feeds this node; this node only writes bone rotations.

var hinge: Node   ## Hinge_model.gd (reads swing_w, chest_yaw, arm_yaw, head_yaw, cloth, lean).
var ok := false
var runs := 0     ## How many frames it changed the pose (tests).
var last_twist := 0.0   ## Chest twist applied last frame (rad). The skeleton restores the animated pose.
                        ## After drawing, so outside code reads the result here (tests, debug).
var last_look := 0.0    ## Head turn applied last frame (rad).
var tip_lift := 0.0     ## Current hand lift that keeps a long blade's tip off the ground (rad).
var min_tip_y := 99.0   ## Lowest tip height seen (m, tests).
var sword_axis_socket := Vector3.UP
var bones := {}
var axes := {}    ## Bone to local axis that points along the limb (or the sword).
const ARM_PITCH := 0.2      ## Blade a little below horizontal (rad).


func setup(sk: Skeleton3D, sword_axis_socket: Vector3) -> void:
	for n in ["Hips", "Spine", "Chest", "Neck", "Head", "HoodTip", "Flap", "SashTail", "Shoulder.R",
			"UpperArm.R", "LowerArm.R", "Hand.R", "WeaponSocket.R", "UpperArm.L", "LowerArm.L"]:
		bones[n] = sk.find_bone(n)
	ok = bones["Chest"] >= 0 and bones["UpperArm.R"] >= 0 and bones["Hand.R"] >= 0
	if not ok:
		return
	axes["UpperArm.R"] = _limb_axis(sk, "UpperArm.R", "LowerArm.R")
	axes["LowerArm.R"] = _limb_axis(sk, "LowerArm.R", "Hand.R")
	axes["UpperArm.L"] = _limb_axis(sk, "UpperArm.L", "LowerArm.L")
	# The sword axis in Hand.R space (the sword rides on WeaponSocket.R, a child of the hand).
	var hand_rest := sk.get_bone_global_rest(bones["Hand.R"])
	var sock_rest := sk.get_bone_global_rest(bones["WeaponSocket.R"]) if bones["WeaponSocket.R"] >= 0 else hand_rest
	var world_axis := sock_rest.basis * sword_axis_socket
	axes["Hand.R"] = (hand_rest.basis.inverse() * world_axis).normalized()
	sword_axis_socket = sword_axis_socket.normalized() if sword_axis_socket.length() > 0.0 else Vector3.UP


func _limb_axis(sk: Skeleton3D, bone: String, child: String) -> Vector3:
	var b := sk.get_bone_global_rest(bones[bone])
	var c := sk.get_bone_global_rest(sk.find_bone(child))
	return (b.basis.inverse() * (c.origin - b.origin)).normalized()


func _process_modification_with_delta(delta: float) -> void:
	_modify()
	_clear_tip(delta)


## Long blades: if the (animated or swung) pose puts the tip below hinge.tip_clearance, raise the sword.
## Hand about the axis that lifts the tip straight up. Smoothed, so it never pops.
func _clear_tip(delta: float) -> void:
	if not ok or hinge == null or bones.get("WeaponSocket.R", -1) < 0:
		return
	var sk := get_skeleton()
	if sk == null:
		return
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
	# Lift the hand in small solved steps until the tip clears (a steep blade needs more than one).
	var total := 0.0
	for i in 4:
		var low := _tip_y(sk, B, blade) - ground - clear
		if low >= 0.0:
			break
		var step := clampf(asin(clampf(-low / maxf(blade, 0.1), 0.0, 1.0)) + 0.015, 0.0, 0.6)
		_lift_hand(sk, B, Bi, step)
		total += step
	# Let go smoothly when the clip no longer needs it (no pop).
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


## Turn the sword hand about the horizontal axis that raises the blade tip.
func _lift_hand(sk: Skeleton3D, B: Transform3D, Bi: Basis, angle: float) -> void:
	var sock := sk.get_bone_global_pose(bones["WeaponSocket.R"])
	var d := B.basis * (sock.basis * sword_axis_socket)
	var side := d.cross(Vector3.UP)
	if side.length() < 0.001:
		return
	_rot(sk, "Hand.R", Quaternion((Bi * side.normalized()).normalized(), angle))


func _modify() -> void:
	if not ok or hinge == null:
		return
	var w: float = hinge.get("swing_w")
	if w < 0.002:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	runs += 1
	var twist_k: float = hinge.get("twist_k")
	var B := sk.global_transform.basis.orthonormalized()
	var Bi := B.inverse()
	var up := (Bi * Vector3.UP).normalized()
	var body_yaw := _yaw_of(B * Vector3.FORWARD)
	# 1. hips, waist, chest twist toward the stroke (the chest leads).
	var chest_yaw: float = hinge.get("chest_yaw")
	var twist := clampf(wrapf(chest_yaw - body_yaw, -PI, PI), -1.3, 1.3) * twist_k * w
	last_twist = twist
	_rot(sk, "Hips", Quaternion(up, twist * 0.22))
	_rot(sk, "Spine", Quaternion(up, twist * 0.33))
	_rot(sk, "Chest", Quaternion(up, twist * 0.45))
	# Lean into the swing a little (forward, toward the blade).
	var lean: float = hinge.get("lean")
	var right_s := (Bi * B.x.normalized()).normalized()
	_rot(sk, "Spine", Quaternion(right_s, -lean * 0.18 * w))
	# 2. the sword arm: upper arm, forearm and sword point along the (lagging) arm yaw.
	var arm_yaw: float = hinge.get("arm_yaw")
	var fwd := Vector3(-sin(arm_yaw), 0.0, -cos(arm_yaw))
	var d_world := (fwd * cos(ARM_PITCH) + Vector3.DOWN * sin(ARM_PITCH)).normalized()
	var d := (Bi * d_world).normalized()
	var side := (Bi * fwd.cross(Vector3.UP)).normalized()   # To the right of the blade.
	_aim(sk, "UpperArm.R", (d * 0.8 + Bi * Vector3.DOWN * 0.45 - side * 0.15).normalized(), w)
	_aim(sk, "LowerArm.R", (d + Bi * Vector3.DOWN * 0.08).normalized(), w)
	_aim(sk, "Hand.R", (d + Bi * Vector3.DOWN * 0.05).normalized(), w)
	# 3. the left arm swings the other way (balance).
	var counter := -clampf(wrapf(arm_yaw - chest_yaw, -PI, PI), -1.0, 1.0) * 0.5 * w
	_rot(sk, "UpperArm.L", Quaternion(up, counter))
	# 4. the head looks along the slash.
	var head_yaw: float = hinge.get("head_yaw")
	var cur_head := _yaw_of(sk.get_bone_global_pose(bones["Head"]).basis * Vector3.FORWARD, B) if bones["Head"] >= 0 else head_yaw
	var look := clampf(wrapf(head_yaw - cur_head, -PI, PI), -1.0, 1.0) * w
	last_look = look
	_rot(sk, "Neck", Quaternion(up, look * 0.4))
	_rot(sk, "Head", Quaternion(up, look * 0.6))
	# 5. cloth follow-through (hood tip, back flap, sash) trails behind the turn.
	var cloth: float = hinge.get("cloth")
	for b in [["HoodTip", 1.0], ["Flap", 0.8], ["SashTail", 1.2]]:
		var k: float = b[1]
		_rot(sk, b[0], Quaternion(up, cloth * k * w))
		_rot(sk, b[0], Quaternion(right_s, -absf(cloth) * 0.6 * k * w))


## World (or skeleton-space when B is given) yaw of a direction, same convention as Player.facing.
func _yaw_of(v: Vector3, B := Basis()) -> float:
	var wv := B * v
	return atan2(-wv.x, -wv.z)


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


func _aim(sk: Skeleton3D, bone: String, target: Vector3, w: float) -> void:
	var i: int = bones.get(bone, -1)
	if i < 0 or not axes.has(bone):
		return
	var g := sk.get_bone_global_pose(i)
	var cur := (g.basis.orthonormalized() * (axes[bone] as Vector3)).normalized()
	if cur.dot(target) > 0.99999:
		return
	var q := Quaternion(cur, target.normalized())
	_rot(sk, bone, Quaternion.IDENTITY.slerp(q, w))
