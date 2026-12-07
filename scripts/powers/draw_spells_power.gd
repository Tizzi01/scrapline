class_name DrawSpellsPower
extends Power

@export var duration := 8.0
@export var reach := 7.0
@export var hold := 5.0   # seconds before it fades
@export var slow := 0.25   # share of their speed
@export var corner_deg := 95.0

var casts := 0
var misses := 0
var field: SlowField = null

var _slasher: Slasher = null
var _spawner: DummySpawner = null
var _player: Node3D = null
var _ends_at := 0.0
var _active := false
var _ink_mat: StandardMaterial3D = null


func _ready() -> void:
	label = "SPELLS"
	description = "8 seconds of endless ink, draw a star and a slow circle spreads from you"
	max_note = "the circle spreads 3 m further"
	cooldown_time = 14.0
	key = 13


func on_maxed() -> void:
	reach += 3.0


func is_on() -> bool:
	return _active


func _activate(ctx: Dictionary) -> void:
	_slasher = ctx.get("slasher") as Slasher
	_spawner = ctx.get("spawner") as DummySpawner
	_player = ctx.get("player") as Node3D
	if _slasher == null:
		return
	_ends_at = Time.get_ticks_msec() / 1000.0 + duration
	get_tree().create_timer(duration, true, false, true).timeout.connect(_end)
	if _active:
		return
	_active = true
	_slasher.ink_scale = 40.0   # as good as endless
	if not _slasher.swing_ended.is_connected(_on_swing):
		_slasher.swing_ended.connect(_on_swing)
	_tint(true)


func _end() -> void:
	if Time.get_ticks_msec() / 1000.0 < _ends_at - 0.05:
		return
	_active = false
	_tint(false)
	if _slasher != null and is_instance_valid(_slasher):
		_slasher.ink_scale = 1.0
		if _slasher.swing_ended.is_connected(_on_swing):
			_slasher.swing_ended.disconnect(_on_swing)


func _on_swing(_len: float) -> void:
	if not _active or _slasher == null or _slasher.state != Slasher.RECOVER:
		return
	var st := _slasher.stroke
	if st.size() < 2:
		return
	if is_star(st.pts, st.length, corner_deg):
		cast(_slasher.hero_pos())
	else:
		misses += 1
		_say("NOT A\nSTAR")


func cast(at: Vector3) -> void:
	casts += 1
	if field != null and is_instance_valid(field):
		field.finish()
	field = SlowField.new()
	field.name = "SpellCircle"
	Power.scene_of(self).add_child(field)
	field.start(at, reach, hold, slow, _spawner)
	Power.burst_ring(self, at, reach, SlowField.COL, 0.5)
	Sfx.play_at(self, "power_vortex", at)
	if _slasher != null and _slasher.juice != null: _slasher.juice.shake(0.3, 0.3)


static func is_star(pts: PackedVector3Array, length: float, corner := 95.0) -> bool:
	if pts.size() < 10 or length < 2.5:
		return false
	if pts[0].distance_to(pts[pts.size() - 1]) > maxf(0.4, length * 0.12):
		return false
	var corners := count_corners(pts, 0.15, corner)
	return corners >= 4 and corners <= 6


static func count_corners(pts: PackedVector3Array, step: float, deg: float) -> int:
	var s := resample(pts, step)
	var n := 0
	var last := -10
	for i in range(2, s.size() - 2):
		var din := s[i] - s[i - 2]
		var dout := s[i + 2] - s[i]
		din.y = 0.0
		dout.y = 0.0
		if din.length() < 1e-4 or dout.length() < 1e-4:
			continue
		var ang := rad_to_deg(acos(clampf(din.normalized().dot(dout.normalized()), -1.0, 1.0)))
		if ang >= deg and i - last > 3:
			n += 1
			last = i
	return n


static func resample(pts: PackedVector3Array, step: float) -> PackedVector3Array:
	var out := PackedVector3Array([pts[0]])
	var carry := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var seg := a.distance_to(b)
		if seg < 1e-5:
			continue
		var s := step - carry
		while s <= seg:
			out.append(a.lerp(b, s / seg))
			s += step
		carry = seg - (s - step)
	return out


func _tint(on: bool) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if _ink_mat == null:
		_ink_mat = StandardMaterial3D.new()
		_ink_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ink_mat.albedo_color = Color(SlowField.COL, 0.2)
		_ink_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var pivot := _player.get_node_or_null("ModelPivot")
	if pivot == null:
		return
	for m in pivot.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if on and mi.material_overlay == null:
			mi.material_overlay = _ink_mat
		elif not on and mi.material_overlay == _ink_mat:
			mi.material_overlay = null


func _say(text: String) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var lbl := btn.get_node_or_null("NameLbl") as Label
	if lbl == null:
		return
	lbl.text = text
	get_tree().create_timer(0.7, true, false, true).timeout.connect(func() -> void:
		if is_instance_valid(lbl) and lbl.text == text:
			lbl.text = label)
