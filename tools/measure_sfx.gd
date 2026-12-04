extends SceneTree
# preps every wav in res://audio/sfx and prints its numbers, so Sfx.GAIN is set from figures:
#   - reads the riff itself (8/16/24/32 bit pcm, float, and the extensible flavour epidemic ships)
#   - rewrites it as plain 16 bit mono pcm, which is what godot imports and what a 3d player wants
#   - trims the silence padding at both ends so a hit lands on the frame it is played
#   - normalizes the peak to -1 dbfs, so the only level control left is Sfx.GAIN
#   godot --headless --path game --script res://tools/measure_sfx.gd

const DIR := "res://audio/sfx"
const TRIM_DB := -54.0
const TAIL_MS := 40.0
const PEAK_DB := -1.0


func _init() -> void:
	var d := DirAccess.open(DIR)
	if d == null:
		push_error("no " + DIR)
		quit(1)
		return
	print("%-10s %8s %8s %7s  %s" % ["name", "peak dB", "rms dB", "secs", "note"])
	for f in d.get_files():
		if f.ends_with(".wav"):
			_prep(DIR + "/" + f)
	quit(0)


func _prep(path: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	var wav := _parse(bytes)
	var name := path.get_file().get_basename()
	if wav.is_empty():
		print("%-10s could not read" % name)
		return
	var mono: PackedFloat32Array = wav["mono"]
	var rate: int = wav["rate"]
	var plain: bool = wav["tag"] == 1 and wav["bits"] == 16 and wav["channels"] == 1 and wav["trimmed"]

	# trim the quiet padding, keep a short tail
	var gate := db_to_linear(TRIM_DB)
	var first := 0
	while first < mono.size() and absf(mono[first]) < gate:
		first += 1
	var last := mono.size() - 1
	while last > first and absf(mono[last]) < gate:
		last -= 1
	last = mini(mono.size() - 1, last + int(rate * TAIL_MS / 1000.0))
	first = maxi(0, first - int(rate * 0.002))
	var cut := mono.slice(first, last + 1)

	# peak to -1 dbfs
	var peak := 0.0
	var sum_sq := 0.0
	for v in cut:
		peak = maxf(peak, absf(v))
	var g := db_to_linear(PEAK_DB) / maxf(peak, 1e-6)
	var out := PackedByteArray()
	out.resize(cut.size() * 2)
	for i in cut.size():
		var v := clampf(cut[i] * g, -1.0, 1.0)
		sum_sq += v * v
		out.encode_s16(i * 2, int(roundf(v * 32767.0)))
	var rms := sqrt(sum_sq / maxf(float(cut.size()), 1.0))

	var note := "ok as is" if plain and absf(peak - db_to_linear(PEAK_DB)) < 0.01 else "rewritten 16 bit mono, trimmed %d ms" % int((mono.size() - cut.size()) * 1000.0 / rate)
	if note != "ok as is":
		_write(path, out, rate)
	print("%-10s %8.1f %8.1f %7.2f  %s" % [name, PEAK_DB, linear_to_db(maxf(rms, 1e-6)), float(cut.size()) / rate, note])


# riff reader: returns {tag, bits, channels, rate, mono (float -1..1), trimmed}
func _parse(b: PackedByteArray) -> Dictionary:
	if b.size() < 44 or b.slice(0, 4).get_string_from_ascii() != "RIFF":
		return {}
	var pos := 12
	var tag := 0
	var channels := 1
	var rate := 44100
	var bits := 16
	var data_at := -1
	var data_len := 0
	while pos + 8 <= b.size():
		var id := b.slice(pos, pos + 4).get_string_from_ascii()
		var size := b.decode_u32(pos + 4)
		if id == "fmt ":
			tag = b.decode_u16(pos + 8)
			channels = b.decode_u16(pos + 10)
			rate = b.decode_u32(pos + 12)
			bits = b.decode_u16(pos + 22)
			if tag == 0xFFFE and size >= 40:   # extensible: the real tag sits in the sub format
				tag = b.decode_u16(pos + 32)
		elif id == "data":
			data_at = pos + 8
			data_len = mini(size, b.size() - data_at)
			break
		pos += 8 + size + (size & 1)
	if data_at < 0:
		return {}
	var bps := bits / 8
	var frames := data_len / (bps * channels)
	var mono := PackedFloat32Array()
	mono.resize(frames)
	for i in frames:
		var acc := 0.0
		for c in channels:
			var at := data_at + (i * channels + c) * bps
			var v := 0.0
			match bits:
				8: v = (float(b.decode_u8(at)) - 128.0) / 128.0
				16: v = float(b.decode_s16(at)) / 32768.0
				24: v = float((b.decode_s32(at - 1) >> 8)) / 8388608.0 if at > 0 else 0.0
				32: v = b.decode_float(at) if tag == 3 else float(b.decode_s32(at)) / 2147483648.0
			acc += v
		mono[i] = acc / channels
	var quiet := db_to_linear(TRIM_DB)
	var trimmed := frames > 0 and (absf(mono[0]) >= quiet or absf(mono[frames - 1]) >= quiet)
	return {"tag": tag, "bits": bits, "channels": channels, "rate": rate, "mono": mono, "trimmed": trimmed}


func _write(path: String, pcm: PackedByteArray, rate: int) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("RIFF")
	f.store_32(36 + pcm.size())
	f.store_string("WAVE")
	f.store_string("fmt ")
	f.store_32(16)
	f.store_16(1)        # pcm
	f.store_16(1)        # mono
	f.store_32(rate)
	f.store_32(rate * 2) # bytes per second
	f.store_16(2)        # block align
	f.store_16(16)       # bits
	f.store_string("data")
	f.store_32(pcm.size())
	f.store_buffer(pcm)
	f.close()
