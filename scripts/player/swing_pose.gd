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


func _limb_axis(sk: Skeleton3D, bone: String, child: String) -> Vector3:
	var b := sk.get_bone_global_rest(bones[bone])
	var c := sk.get_bone_global_rest(sk.find_bone(child))
	return (b.basis.inverse() * (c.origin - b.origin)).normalized()


func _process_modification_with_delta(_delta: float) -> void:
	_modify()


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
