class_name WindcutPower
extends Power
# 12 s of long range slashing, every swing throws wind

@export var duration := 12.0
@export var straight_min := 0.98   # chord / length
@export var scribble_deg := 200.0
@export var reel_time := 0.5

var shots := 0
var fizzles := 0
var last_kind := ""

var _slasher: Slasher = null
var _ends_at := 0.0
var _active := false


func _ready() -> void:
	label = "WINDCUT"
	description = "every swing throws wind for 12 seconds, straight line = needle, curve = wave, scribble = you reel"
	max_note = "lasts 5 seconds longer"
	cooldown_time = 10.0
	key = 12


func on_maxed() -> void:
	duration += 5.0


func is_on() -> bool:
	return _active


func _activate(ctx: Dictionary) -> void:
	_slasher = ctx.get("slasher") as Slasher
	if _slasher == null:
		return
	_ends_at = Time.get_ticks_msec() / 1000.0 + duration
	get_tree().create_timer(duration, true, false, true).timeout.connect(_end)

	var player := ctx.get("player") as Node3D
	if player != null:
		Power.burst_ring(self, player.global_position, 3.5, WindBlade.COL_WIND, 0.3)

	# already on, only the end moves
	if _active:
		return
	_active = true
	if not _slasher.swing_ended.is_connected(_on_swing):
		_slasher.swing_ended.connect(_on_swing)


func _end() -> void:
	if Time.get_ticks_msec() / 1000.0 < _ends_at - 0.05:
		return   # older timer
	_active = false
	if _slasher != null and is_instance_valid(_slasher):
		if _slasher.swing_ended.is_connected(_on_swing):
			_slasher.swing_ended.disconnect(_on_swing)


func _on_swing(_len: float) -> void:
	if not _active or _slasher == null or _slasher.state != Slasher.RECOVER:
		return
	var st := _slasher.stroke
	if st.size() < 2 or st.length < 0.25:
		return
	var kind := classify(st.pts, st.length, straight_min, scribble_deg)
	last_kind = kind
	var start := st.pts[0]
	var end := st.pts[st.size() - 1]
	var chord := end - start
	chord.y = 0.0
	var d := chord.normalized() if chord.length() > 0.05 else st.tangent(st.length)
	var at := _slasher.hero_pos() + start + Vector3.UP * 0.95   # flies from where the line began
	match kind:
		"needle":
			WindBlade.needle(_slasher, at, d)
			shots += 1
		"wave":
			# the arc he drew, thrown out away from him
			var mid := st.at(st.length * 0.5)
			var out := Vector3(mid.x, 0.0, mid.z)
			if out.length() < 0.2:
				out = Vector3(-d.z, 0.0, d.x)   # chord through him, throw it sideways
			var b := WindBlade.wave(_slasher, _slasher.hero_pos() + mid + Vector3.UP * 0.95, out)
			var k := clampf(chord.length() / 2.4, 0.6, 1.6)
			b.scale = Vector3(k, 1.0, 1.0)
			b.half_w *= k
			shots += 1
		_:
			fizzles += 1
			_slasher.fizzle(reel_time)


static func classify(pts: PackedVector3Array, length: float, straight := 0.9, scribble := 200.0) -> String:
	if pts.size() < 2 or length < 0.01:
		return "scribble"
	var chord := pts[pts.size() - 1].distance_to(pts[0])
	if chord / length >= straight:
		return "needle"
	if bending(pts, 0.2) > deg_to_rad(scribble):
		return "scribble"
	return "wave"


# radians, sampled every step m to skip finger wobble
static func bending(pts: PackedVector3Array, step: float) -> float:
	var total := 0.0
	var last := pts[0]
	var prev_dir := Vector3.ZERO
	for i in range(1, pts.size()):
		var p := pts[i]
		if p.distance_to(last) < step and i < pts.size() - 1:
			continue
		var d := p - last
		d.y = 0.0
		if d.length() < 1e-4:
			continue
		d = d.normalized()
		if prev_dir != Vector3.ZERO:
			total += acos(clampf(prev_dir.dot(d), -1.0, 1.0))
		prev_dir = d
		last = p
	return total
