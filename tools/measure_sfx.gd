extends SceneTree
# builds the shipped sounds from audio/raw and prints their numbers

const RAW_DIR := "res://audio/raw"
const SFX_DIR := "res://audio/sfx"

# raw variants per slot in order, "@name" reads the shipped file itself
const PROMOTE := {
	"swing": ["es_swing_2", "es_swing_1", "es_swing_pole"],
	"cut": ["gen_cut_4", "gen_cut_1", "gen_cut_2"],
	"kill": ["gen_kill_3", "es_kill_shutoff"],
	"hurt": ["gen_hurt_1", "gen_hurt_2"],
	"spawn": ["gen_spawn_2", "gen_spawn_1"],
	"clang": ["gen_clang_1", "gen_clang_2"],
	"power_stop": ["gen_stop_1", "gen_stop_2"],
	"power_step": ["gen_step_1", "gen_step_2"],
	"power_vortex": ["gen_vortex_2"],
	"power_nuke": ["gen_nuke_1", "es_nuke_blast"],
	"power_slam": ["gen_slam_1", "es_slam_hit"],
	"power_bolt": ["gen_bolt_1", "es_bolt_zap"],
	"power_rage": ["gen_rage_2"],
	"power_warp": ["gen_warp_2", "gen_warp_1"],
	"power_void": ["gen_void_2"],
	"power_shield": ["gen_shield_2", "es_shield_powerup"],
	"vent_blast": ["gen_vent_blast"],
	"vent_warn": ["gen_vent_warn"],
	"molten": ["gen_molten"],
	"hook": ["gen_hook"],
	"orb": ["gen_orb"],
	"combo": ["gen_combo"],
	"overdrive": ["gen_overdrive"],
	"callout": ["gen_callout"],
	"powerlevel": ["gen_powerlevel"],
	"tap": ["gen_tap"],
	"footstep": ["gen_step_a", "gen_step_d"],
	"swing_loop": ["gen_blade_loop_1"],
}

# no trim, no fade, keeps the seam
const LOOPS := ["swing_loop"]

# max length in ms
const MAX_MS := {
	"swing": 220, "cut": 320, "kill": 650, "clang": 300, "hurt": 280, "die": 900, "spawn": 220,
	"levelup": 1100, "tap": 120, "footstep": 180,
	"power_stop": 900, "power_step": 260, "power_vortex": 1100, "power_nuke": 1500, "power_slam": 600,
	"power_bolt": 300, "power_rage": 800, "power_warp": 700, "power_void": 1000, "power_shield": 700,
	"vent_blast": 900, "vent_warn": 2000, "molten": 500, "hook": 500,
	"orb": 500, "combo": 900, "overdrive": 1000, "callout": 600, "powerlevel": 900,
}

const TRIM_DB := -50.0
const TAIL_MS := 30.0
const FADE_MS := 40.0
const PEAK_DB := -1.0
const HIGHPASS_HZ := 90.0
const DEFAULT_MAX_MS := 1200.0

func _init() -> void:
	print("%-14s %7s %7s %6s %6s %6s %5s  %s" % ["name", "peak", "rms", "secs", "atk ms", "brite", "low", "note"])
	_dir(RAW_DIR, "candidate")
	for name in PROMOTE:
		var sources: Array = PROMOTE[name]
		# read everything first, "@swing" gets rewritten below
		var wavs := []
		for s in sources:
			var src: String = "%s/%s.wav" % [SFX_DIR, String(s).trim_prefix("@")] if String(s).begins_with("@") else "%s/%s.wav" % [RAW_DIR, s]
			wavs.append([src, _parse(FileAccess.get_file_as_bytes(src))])
		for i in wavs.size():
			var out := "%s/%s%s.wav" % [SFX_DIR, name, "" if i == 0 else "_%d" % (i + 1)]
			_build(name, wavs[i][0], wavs[i][1], out)
	_dir(SFX_DIR, "shipped")
	quit(0)


func _dir(dir: String, note: String) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	var files := Array(d.get_files())
	files.sort()
	for f in files:
		if f.ends_with(".wav"):
			var wav := _parse(FileAccess.get_file_as_bytes(dir + "/" + f))
			if wav.is_empty():
				print("%-14s could not read" % f.get_basename())
				continue
			_print(f.get_basename(), _metrics(wav["mono"], wav["rate"]), "%s %d bit %d ch" % [note, wav["bits"], wav["channels"]])


func _build(slot: String, src: String, wav: Dictionary, out: String) -> void:
	if wav.is_empty():
		print("%-14s missing source %s" % [slot, src])
		return
	var rate: int = wav["rate"]
	var mono: PackedFloat32Array = wav["mono"]
	mono = _highpass(mono, rate)
	if not LOOPS.has(slot):
		mono = _trim(mono, rate)
		var max_ms: float = float(MAX_MS.get(slot, DEFAULT_MAX_MS))
		mono = _cut(mono, rate, max_ms)
	mono = _peak(mono)
	var pcm := PackedByteArray()
	pcm.resize(mono.size() * 2)
	for i in mono.size():
		pcm.encode_s16(i * 2, int(roundf(clampf(mono[i], -1.0, 1.0) * 32767.0)))
	_write(out, pcm, rate)
	_print(out.get_file().get_basename(), _metrics(mono, rate), "built from " + src.get_file())


func _print(name: String, m: Dictionary, note: String) -> void:
	print("%-14s %7.1f %7.1f %6.2f %6.1f %6.2f %5.2f  %s" % [name, m["peak"], m["rms"], m["secs"], m["attack_ms"], m["bright"], m["low"], note])


func _metrics(x: PackedFloat32Array, rate: int) -> Dictionary:
	var n := x.size()
	if n == 0:
		return {"peak": -99.0, "rms": -99.0, "secs": 0.0, "attack_ms": 0.0, "bright": 0.0, "low": 0.0}
	var peak := 0.0
	var sum_sq := 0.0
	var crossings := 0
	for i in n:
		var v := x[i]
		peak = maxf(peak, absf(v))
		sum_sq += v * v
		if i > 0 and (v >= 0.0) != (x[i - 1] >= 0.0):
			crossings += 1
	var attack := 0
	while attack < n and absf(x[attack]) < peak * 0.9:
		attack += 1
	var lp := 0.0
	var low_sq := 0.0
	var a := 1.0 - exp(-TAU * 120.0 / rate)
	for i in n:
		lp += a * (x[i] - lp)
		low_sq += lp * lp
	return {
		"peak": linear_to_db(maxf(peak, 1e-6)),
		"rms": linear_to_db(maxf(sqrt(sum_sq / n), 1e-6)),
		"secs": float(n) / rate,
		"attack_ms": attack * 1000.0 / rate,
		"bright": crossings / (float(n) * 1000.0 / rate),
		"low": low_sq / maxf(sum_sq, 1e-9),
	}


func _highpass(x: PackedFloat32Array, rate: int) -> PackedFloat32Array:
	var out := x.duplicate()
	var rc := 1.0 / (TAU * HIGHPASS_HZ)
	var dt := 1.0 / rate
	var a := rc / (rc + dt)
	for pass_n in 2:
		var prev_in := 0.0
		var prev_out := 0.0
		for i in out.size():
			var v := out[i]
			var y := a * (prev_out + v - prev_in)
			prev_in = v
			prev_out = y
			out[i] = y
	return out


func _trim(x: PackedFloat32Array, rate: int) -> PackedFloat32Array:
	var gate := db_to_linear(TRIM_DB)
	var first := 0
	while first < x.size() and absf(x[first]) < gate:
		first += 1
	var last := x.size() - 1
	while last > first and absf(x[last]) < gate:
		last -= 1
	last = mini(x.size() - 1, last + int(rate * TAIL_MS / 1000.0))
	first = maxi(0, first - int(rate * 0.001))
	return x.slice(first, last + 1)


# 2 ms fade in, no click
func _cut(x: PackedFloat32Array, rate: int, max_ms: float) -> PackedFloat32Array:
	var out := x.slice(0, mini(x.size(), int(rate * max_ms / 1000.0)))
	var fade_n := mini(out.size(), int(rate * FADE_MS / 1000.0))
	for i in fade_n:
		out[out.size() - 1 - i] *= float(i) / fade_n
	var fin := mini(out.size(), int(rate * 0.002))
	for i in fin:
		out[i] *= float(i) / fin
	return out


func _peak(x: PackedFloat32Array) -> PackedFloat32Array:
	var peak := 0.0
	for v in x:
		peak = maxf(peak, absf(v))
	var g := db_to_linear(PEAK_DB) / maxf(peak, 1e-6)
	var out := x.duplicate()
	for i in out.size():
		out[i] *= g
	return out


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
			if tag == 0xFFFE and size >= 40:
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
	return {"tag": tag, "bits": bits, "channels": channels, "rate": rate, "mono": mono}


func _write(path: String, pcm: PackedByteArray, rate: int) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("RIFF")
	f.store_32(36 + pcm.size())
	f.store_string("WAVE")
	f.store_string("fmt ")
	f.store_32(16)
	f.store_16(1)
	f.store_16(1)
	f.store_32(rate)
	f.store_32(rate * 2)
	f.store_16(2)
	f.store_16(16)
	f.store_string("data")
	f.store_32(pcm.size())
	f.store_buffer(pcm)
	f.close()
