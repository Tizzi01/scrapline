class_name SwingStroke
extends RefCounted
# pure data, flat offsets from the player

const MIN_STEP := 0.04
const SUB_STEP := 0.12
const CENTRE := 0.12        # this close to the player doesnt count as turning

var pts := PackedVector3Array()
var cum := PackedFloat32Array()   # arc length at each point
var length := 0.0
var radius := 2.6
var ink := 12.0
var max_rot := TAU * 0.75
var rot := 0.0
var rot_min := 0.0
var rot_max := 0.0
var full := false
var clamped := 0
var out_of_ink := false
var out_of_turn := false


func reset() -> void:
	pts.clear()
	cum.clear()
	length = 0.0
	rot = 0.0
	rot_min = 0.0
	rot_max = 0.0
	full = false
	clamped = 0
	out_of_ink = false
	out_of_turn = false


func begin(p: Vector3, ring_radius: float, ink_len: float, max_rotation: float) -> bool:
	reset()
	radius = ring_radius
	ink = ink_len
	max_rot = max_rotation

	p.y = 0.0
	if p.length() > radius:
		return false
	pts.append(p)
	cum.append(0.0)
	return true


func size() -> int:
	return pts.size()


func is_empty() -> bool:
	return pts.is_empty()


func ink_left() -> float:
	return maxf(0.0, ink - length)


func sweep() -> float:
	return rot_max - rot_min


func add(p: Vector3) -> bool:
	if pts.is_empty() or full:
		return false

	p.y = 0.0
	if p.length() > radius:
		clamped += 1
		full = true   # the line stops at the ring
		return false

	var last := pts[pts.size() - 1]
	var d := last.distance_to(p)
	if d < MIN_STEP:
		return false

	var n := maxi(1, ceili(d / SUB_STEP))
	var grew := false
	for i in n:
		if full:
			break
		grew = _push(last.lerp(p, float(i + 1) / n)) or grew
	return grew


func _push(q: Vector3) -> bool:
	var prev := pts[pts.size() - 1]
	var d := prev.distance_to(q)
	if d < 1e-4:
		return false
	var k := 1.0

	if prev.length() > CENTRE and q.length() > CENTRE:
		var da := wrapf(atan2(q.z, q.x) - atan2(prev.z, prev.x), -PI, PI)
		var nr := rot + da
		var over := maxf(maxf(rot_max, nr) - minf(rot_min, nr) - max_rot, 0.0)
		if over > 0.0 and absf(da) > 1e-6:
			k = minf(k, clampf(1.0 - over / absf(da), 0.0, 1.0))
			out_of_turn = true
			full = true

	if length + d * k > ink:
		k = minf(k, clampf((ink - length) / d, 0.0, 1.0))
		out_of_ink = true
		full = true

	if k < 1.0:
		q = prev.lerp(q, k)
		d *= k
	if d < 1e-4:
		return false

	if prev.length() > CENTRE and q.length() > CENTRE:
		rot += wrapf(atan2(q.z, q.x) - atan2(prev.z, prev.x), -PI, PI)
		rot_min = minf(rot_min, rot)
		rot_max = maxf(rot_max, rot)
	length += d
	pts.append(q)
	cum.append(length)
	return true


func _index(s: float) -> int:
	var lo := 0
	var hi := cum.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	return mini(lo, maxi(0, pts.size() - 2))


func at(s: float) -> Vector3:
	if pts.size() == 1:
		return pts[0]
	s = clampf(s, 0.0, length)
	var i := _index(s)
	var seg := cum[i + 1] - cum[i]
	return pts[i].lerp(pts[i + 1], (s - cum[i]) / maxf(seg, 1e-5))


# smoothed over a few cm
func tangent(s: float) -> Vector3:
	if pts.size() < 2:
		return Vector3.ZERO
	var a := at(s - 0.08)
	var b := at(s + 0.08)
	var t := b - a
	if t.length() < 1e-4:
		t = pts[pts.size() - 1] - pts[0]
	return t.normalized() if t.length() > 1e-4 else Vector3.ZERO


func closest() -> Vector3:
	var best := pts[0] if not pts.is_empty() else Vector3.ZERO
	for p in pts:
		if p.length() < best.length():
			best = p
	return best


# tests only
func distance_to(p: Vector3) -> float:
	p.y = 0.0
	if pts.size() == 1:
		return p.distance_to(pts[0])
	var best := INF
	for i in pts.size() - 1:
		var c := Geometry3D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
		best = minf(best, c.distance_to(p))
	return best
