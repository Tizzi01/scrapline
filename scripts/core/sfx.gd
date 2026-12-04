class_name Sfx
extends Object
# every sound effect goes through here, so the mix lives in one place
# a name maps to res://audio/sfx/<name>.wav and a gain in db; a missing file just stays silent
# gains come from tools/measure_sfx.gd (peak and loudness of each file) so nothing sticks out

const DIR := "res://audio/sfx/"

# name -> db on top of the file. every file is peaked at -1 dbfs by the prep tool, these gains put
# the loudness (rms) where it belongs: hits about -16, hinge feedback -14 to -16, the frequent
# swing at -24, pops and taps at -22 to -24. nothing above +3 so a peak never clips the bus
const GAIN := {
	"swing": -7.0,     # rms -17.1 in the file
	"cut": -2.0,       # rms -13.8
	"kill": 3.0,       # rms -21.0, long and gritty, capped
	"clang": -4.0,     # rms -12.0
	"hurt": -3.5,      # rms -12.5
	"die": 1.0,        # rms -15.4
	"spawn": 3.0,      # rms -25.8, tiny pop, capped
	"levelup": 1.0,    # rms -17.3
	"tap": -10.0,      # rms -13.4
}

static var enabled := true
static var _cache := {}


static func stream(sound: String) -> AudioStream:
	if _cache.has(sound):
		return _cache[sound]
	var path := DIR + sound + ".wav"
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	_cache[sound] = s
	return s


# flat sound (hud, menu, hinge himself). a little pitch jitter so repeats never sound like a loop
static func play(owner_node: Node, sound: String, jitter := 0.06, extra_db := 0.0) -> void:
	var s := stream(sound)
	if s == null or not enabled or owner_node == null or not owner_node.is_inside_tree():
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = GAIN.get(sound, 0.0) + extra_db
	p.pitch_scale = 1.0 + randf_range(-jitter, jitter)
	owner_node.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


# a sound at a spot in the yard, so robots far from hinge sound far
static func play_at(owner_node: Node, sound: String, at: Vector3, jitter := 0.06, extra_db := 0.0) -> void:
	var s := stream(sound)
	if s == null or not enabled or owner_node == null or not owner_node.is_inside_tree():
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = GAIN.get(sound, 0.0) + extra_db
	p.pitch_scale = 1.0 + randf_range(-jitter, jitter)
	p.unit_size = 12.0
	p.max_db = 3.0
	owner_node.add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	p.play()
