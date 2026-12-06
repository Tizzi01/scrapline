class_name Sfx
extends Object
# all sfx go through here, name = audio/sfx/name.wav + name_2.wav etc, round robin

const DIR := "res://audio/sfx/"
const BUS := "SFX"
const BUS_DB := -8.0
const MAX_VARIANTS := 6

# db per name, hits in front, swings and taps behind
const GAIN := {
	"swing": -8.0,
	"cut": 3.0,   # peaky, +3 is the cap
	"kill": 1.0,
	"clang": 3.0,
	"hurt": 3.0,
	"die": 0.0,
	"spawn": -4.0,
	"levelup": 1.0,
	"tap": -3.0,
	"power_stop": 0.0,
	"power_step": -4.0,
	"power_vortex": 0.0,
	"power_nuke": 2.0,
	"power_slam": 2.0,
	"power_bolt": -3.0,
	"power_rage": 0.0,
	"power_warp": 0.0,
	"power_void": 0.0,
	"power_shield": -1.0,
	"vent_blast": -4.0,
	"vent_warn": -8.0,
	"molten": -2.0,
	"hook": 0.0,
	"orb": -4.0,
	"combo": -2.0,
	"overdrive": 0.0,
	"callout": -3.0,
	"powerlevel": -2.0,
	"footstep": -20.0,   # half as loud as the first try
	"swing_loop": -10.0,
}

# footstep_3 and _4 are still on disk, unused
const COUNT := {
	"footstep": 2,
}

# how many can play at once
const VOICES := {
	"footstep": 2,
	"swing": 2,
	"cut": 4,
	"kill": 3,
	"clang": 2,
	"spawn": 3,
}
const DEFAULT_VOICES := 2
const PITCH_JITTER := 0.06   # about a semitone
const DB_JITTER := 1.5

static var enabled := true

# only these play until the mix is approved, tests set everything = true
const LIVE := ["footstep", "swing_loop"]
static var everything := false
static var _cache := {}
static var _last := {}
static var _live := {}
static var _bus_ready := false


static func setup_bus() -> void:
	if _bus_ready:
		return
	_bus_ready = true
	if AudioServer.get_bus_index(BUS) == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, "Master")
		AudioServer.set_bus_volume_db(i, BUS_DB)
		var comp := AudioEffectCompressor.new()
		comp.threshold = -14.0
		comp.ratio = 3.0
		comp.attack_us = 3000.0
		comp.release_ms = 120.0
		comp.gain = 0.0
		AudioServer.add_bus_effect(i, comp)
	var master := AudioServer.get_bus_index("Master")
	var has_limiter := false
	for e in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, e) is AudioEffectHardLimiter:
			has_limiter = true
	if not has_limiter:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		lim.pre_gain_db = 0.0
		lim.release = 0.08
		AudioServer.add_bus_effect(master, lim)


static func variants(sound: String) -> Array:
	if _cache.has(sound):
		return _cache[sound]
	var out := []
	var first := DIR + sound + ".wav"
	if ResourceLoader.exists(first):
		out.append(load(first))
	var limit: int = COUNT.get(sound, MAX_VARIANTS)
	for n in range(2, limit + 1):
		var p := "%s%s_%d.wav" % [DIR, sound, n]
		if ResourceLoader.exists(p):
			out.append(load(p))
	_cache[sound] = out
	return out


static func stream(sound: String) -> AudioStream:
	var v := variants(sound)
	return null if v.is_empty() else v[0]


static func _pick(sound: String) -> AudioStream:
	if not everything and not LIVE.has(sound):
		return null
	var v := variants(sound)
	if v.is_empty():
		return null
	if v.size() == 1:
		return v[0]
	var last: int = _last.get(sound, -1)
	var i := randi() % v.size()
	if i == last:
		i = (i + 1 + randi() % (v.size() - 1)) % v.size()
	_last[sound] = i
	return v[i]


static func play(owner_node: Node, sound: String, jitter := PITCH_JITTER, extra_db := 0.0) -> void:
	var s := _pick(sound)
	if s == null or not enabled or owner_node == null or not owner_node.is_inside_tree():
		return
	setup_bus()
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = BUS
	p.volume_db = GAIN.get(sound, 0.0) + extra_db + randf_range(-DB_JITTER, DB_JITTER)
	p.pitch_scale = 1.0 + randf_range(-jitter, jitter)
	_start(sound, p, owner_node)


# variant -1 = round robin
static func play_at(owner_node: Node, sound: String, at: Vector3, jitter := PITCH_JITTER, extra_db := 0.0,
		pitch := 1.0, variant := -1) -> void:
	var s: AudioStream
	if variant >= 0:
		if not enabled or (not everything and not LIVE.has(sound)):
			return
		var v := variants(sound)
		s = null if v.is_empty() else v[clampi(variant, 0, v.size() - 1)]
	else:
		s = _pick(sound)
	if s == null or not enabled or owner_node == null or not owner_node.is_inside_tree():
		return
	setup_bus()
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = BUS
	p.volume_db = GAIN.get(sound, 0.0) + extra_db + randf_range(-DB_JITTER, DB_JITTER)
	p.pitch_scale = pitch * (1.0 + randf_range(-jitter, jitter))
	p.unit_size = 14.0
	p.max_db = 0.0
	p.attenuation_filter_cutoff_hz = 12000.0
	_start(sound, p, owner_node)
	p.global_position = at


# caller sets volume_db and pitch_scale every frame and frees it
static func loop_voice(owner_node: Node, sound: String, at: Vector3) -> AudioStreamPlayer3D:
	var s := _pick(sound)
	if s == null or not enabled or owner_node == null or not owner_node.is_inside_tree():
		return null
	setup_bus()
	var wav := s.duplicate() as AudioStreamWAV
	if wav != null:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = wav.data.size() / (4 if wav.stereo else 2)   # 16 bit
	var p := AudioStreamPlayer3D.new()
	p.stream = wav if wav != null else s
	p.bus = BUS
	p.volume_db = -60.0
	p.unit_size = 14.0
	p.max_db = 0.0
	owner_node.add_child(p)
	p.global_position = at
	p.play()
	return p


# not in the mix table so it always plays
static func play_stream(owner_node: Node, s: AudioStream, db := 0.0, cut_end := 0.0, fade := 0.0) -> AudioStreamPlayer:
	if s == null or not enabled or owner_node == null or not owner_node.is_inside_tree():
		return null
	setup_bus()
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = BUS
	p.volume_db = db
	owner_node.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	var length := s.get_length()
	if length > 0.0 and (cut_end > 0.0 or fade > 0.0):
		var stop_at := maxf(0.05, length - cut_end)
		var tw := owner_node.create_tween().set_ignore_time_scale(true)
		tw.tween_interval(maxf(0.0, stop_at - fade))
		tw.tween_property(p, "volume_db", db - 40.0, minf(fade, stop_at)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_callback(p.queue_free)
	return p


static func _start(sound: String, p: Node, owner_node: Node) -> void:
	var live: Array = _live.get(sound, [])
	live = live.filter(func(x): return is_instance_valid(x) and x.playing)
	var cap: int = VOICES.get(sound, DEFAULT_VOICES)
	while live.size() >= cap:
		var old: Node = live.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	owner_node.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	live.append(p)
	_live[sound] = live


static func live_count(sound: String) -> int:
	var live: Array = _live.get(sound, [])
	return live.filter(func(x): return is_instance_valid(x) and x.playing).size()


static func reload() -> void:
	_cache.clear()
	_last.clear()
