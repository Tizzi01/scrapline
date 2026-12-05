class_name Sfx
extends Object

const DIR := "res://audio/sfx/"

const GAIN := {
	"swing": -7.0,
	"cut": -2.0,
	"kill": 3.0,
	"clang": -4.0,
	"hurt": -3.5,
	"die": 1.0,
	"spawn": 3.0,
	"levelup": 1.0,
	"tap": -10.0,
}

static var enabled := false
static var _cache := {}


static func stream(sound: String) -> AudioStream:
	if _cache.has(sound):
		return _cache[sound]
	var path := DIR + sound + ".wav"
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	_cache[sound] = s
	return s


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
