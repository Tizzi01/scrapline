class_name SwingStroke
extends RefCounted
## ONE drawn stroke for the swing (pure data, no nodes, so the tests can drive it directly).
## Points are offsets from Hinge on the ground (y = 0), so the line moves with him if he walks.
## Rules (the owner's design):
##   - the ring is an AREA: any line inside it is fine (near, far, zigzags, curves, straight cuts);
##   - a stroke that STARTS outside the ring does nothing (begin() returns false);
##   - later points outside the ring are pulled back onto its edge;
##   - INK: the total length is capped (0.75 x the ring's circumference by default). When it runs
## Out the stroke just stops taking points. Ink refills fully for the next stroke;.
##   - ROTATION: the line may wind at most max_rot around HINGE (the same 270 degrees), so a tight
## Spiral can never make him spin round and round within the ink.

const MIN_STEP := 0.04      ## Points closer than this (m) are skipped.
const SUB_STEP := 0.12      ## Long finger jumps are split into steps this long (m).
const CENTRE := 0.12        ## Points this close to Hinge do not count toward the rotation.

var pts := PackedVector3Array()
var cum := PackedFloat32Array()   ## Arc length at each point.
var length := 0.0
var radius := 2.6
var ink := 12.0
var max_rot := TAU * 0.75
var rot := 0.0                     ## Winding so far (rad, signed, around Hinge).
var rot_min := 0.0
var rot_max := 0.0
var full := false                  ## Ink or rotation used up.
var clamped := 0                   ## Points pulled back onto the ring edge.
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


## Start a stroke at `p` (offset from Hinge). False (and an empty stroke) if it starts outside the ring.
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


## Add the finger's next point. Returns true if the line grew.
func add(p: Vector3) -> bool:
	if pts.is_empty() or full:
		return false
	p.y = 0.0
	if p.length() > radius:
		p = p.normalized() * radius * 0.999
		clamped += 1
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
	# The winding around Hinge.
	if prev.length() > CENTRE and q.length() > CENTRE:
		var da := wrapf(atan2(q.z, q.x) - atan2(prev.z, prev.x), -PI, PI)
		var nr := rot + da
		var over := maxf(maxf(rot_max, nr) - minf(rot_min, nr) - max_rot, 0.0)
		if over > 0.0 and absf(da) > 1e-6:
			k = minf(k, clampf(1.0 - over / absf(da), 0.0, 1.0))
			out_of_turn = true
			full = true
	# The ink.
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
	# Last point with cum <= s (binary search).
	var lo := 0
	var hi := cum.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	return mini(lo, maxi(0, pts.size() - 2))


## The point `s` metres along the line (clamped to its ends).
func at(s: float) -> Vector3:
	if pts.size() == 1:
		return pts[0]
	s = clampf(s, 0.0, length)
	var i := _index(s)
	var seg := cum[i + 1] - cum[i]
	return pts[i].lerp(pts[i + 1], (s - cum[i]) / maxf(seg, 1e-5))


## The line's direction at `s` (unit, flat), smoothed over a few cm.
func tangent(s: float) -> Vector3:
	if pts.size() < 2:
		return Vector3.ZERO
	var a := at(s - 0.08)
	var b := at(s + 0.08)
	var t := b - a
	if t.length() < 1e-4:
		t = pts[pts.size() - 1] - pts[0]
	return t.normalized() if t.length() > 1e-4 else Vector3.ZERO


## The point closest to Hinge (for the step back).
func closest() -> Vector3:
	var best := pts[0] if not pts.is_empty() else Vector3.ZERO
	for p in pts:
		if p.length() < best.length():
			best = p
	return best


## Distance from a flat offset to the line (tests).
func distance_to(p: Vector3) -> float:
	p.y = 0.0
	if pts.size() == 1:
		return p.distance_to(pts[0])
	var best := INF
	for i in pts.size() - 1:
		var c := Geometry3D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
		best = minf(best, c.distance_to(p))
	return best
