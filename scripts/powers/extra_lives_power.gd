class_name ExtraLivesPower
extends Power
# fires on its own, the button just shows the count

@export var lives := 3
@export var come_back: AudioStream = preload("res://audio/sfx/extra_life.mp3")
@export var cut_end := 0.15   # seconds cut off the end of the sound
@export var fade_out := 0.6

var _health: HingeHealth = null
var _lives_left := 0


func _ready() -> void:
	label = "LIVES"
	description = "3 spare lives: lose your last heart and you are back up at once"
	max_note = "two more lives"
	cooldown_time = 0.0
	key = 11   # no number key
	cast_kick = false
	_lives_left = lives


func on_maxed() -> void:
	lives += 2
	_lives_left += 2


func has_target(_ctx: Dictionary) -> bool:
	return false


func _process(_d: float) -> void:
	if _health == null or not is_instance_valid(_health):
		var scene := Power.scene_of(self)
		var player := scene.get_node_or_null("Player") if scene != null else null
		_health = player.get_node_or_null("HingeHealth") as HingeHealth if player != null else null
		if _health != null and not _health.died.is_connected(_on_died):
			_health.died.connect(_on_died)
	_show_lives()


func _on_died() -> void:
	if _lives_left <= 0 or _health == null:
		return
	_lives_left -= 1
	uses += 1
	_health.revive()
	Sfx.play_stream(self, come_back, 0.0, cut_end, fade_out)
	activated.emit()


func lives_left() -> int:
	return _lives_left


func _show_lives() -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var want := "LIVES x%d" % _lives_left
	for l in btn.find_children("*", "Label", true, false):
		var lbl := l as Label
		if lbl.text.begins_with("LIVES") and lbl.text != want:
			lbl.text = want
