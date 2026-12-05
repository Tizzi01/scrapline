extends SceneTree

const MANIFEST := "res://tools/sfx_manifest.json"
const OUT_DIR := "res://audio/sfx"

var _left := 0


var _started := false


# root isnt in the tree until the first frame
func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_start()
	return false


func _start() -> void:
	var f := FileAccess.open(MANIFEST, FileAccess.READ)
	if f == null:
		push_error("no manifest at " + MANIFEST)
		quit(1)
		return
	var items = JSON.parse_string(f.get_as_text())
	if not (items is Array):
		push_error("manifest is not a list")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	for it in items:
		var dir: String = it.get("dir", OUT_DIR)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		var path := "%s/%s.%s" % [dir, it["name"], it.get("ext", "wav")]
		if FileAccess.file_exists(path):
			print("have    ", path)
			continue
		_left += 1
		var http := HTTPRequest.new()
		root.add_child(http)
		http.download_file = ProjectSettings.globalize_path(path)
		http.request_completed.connect(_done.bind(path, http))
		var err := http.request(String(it["url"]))
		if err != OK:
			push_error("request failed for %s: %d" % [path, err])
			_done(-1, 0, PackedStringArray(), PackedByteArray(), path, http)
	if _left == 0:
		print("nothing to fetch")
		quit(0)


func _done(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray, path: String, http: HTTPRequest) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		print("fetched ", path)
	else:
		push_error("failed  %s (result %d, http %d)" % [path, result, code])
	http.queue_free()
	_left -= 1
	if _left <= 0:
		quit(0)
