class_name Juice
extends Node
## Hit-stop, slow-mo and camera shake in one place (so they never fight over Engine.time_scale).
## All timings are REAL time, so a hit-stop also ends while the game clock is frozen.
## Values come from the caller (Slasher reads them from settings/slash.tres).

var rig: CamRig
var draw_slowmo := 1.0          ## ONE FINGER: time scale while the finger is down (1 = off).
var _stop_until := 0            ## Usec.
var _slow_until := 0
var _slow_scale := 1.0
var _shake_until := 0
var _shake_len := 1
var _shake_amp := 0.0
var _shake_dir := Vector3.ZERO
var hitstops := 0               ## Counters (tests, stats).
## A hit-stop slows time to this, not to 0: Godot still runs physics steps while time_scale is 0,.
## Just with a zero delta, and resting rigid bodies (cut parts) can blow up to NaN on that.
const STOP_SCALE := 0.02


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100


static func now() -> int:
	return Time.get_ticks_usec()


func hitstop(ms: float) -> void:
	if ms <= 0.0:
		return
	hitstops += 1
	_stop_until = maxi(_stop_until, now() + int(ms * 1000.0))
	_apply()


func slowmo(scale: float, seconds: float) -> void:
	if seconds <= 0.0:
		return
	_slow_scale = minf(_slow_scale if now() < _slow_until else 1.0, scale)
	_slow_until = maxi(_slow_until, now() + int(seconds * 1e6))
	_apply()


## A kick along `dir` (world, flat) that rings out over `seconds`.
func shake(amp: float, seconds: float, dir := Vector3.ZERO) -> void:
	if amp <= 0.0:
		return
	_shake_amp = maxf(amp, _shake_amp if now() < _shake_until else 0.0)
	_shake_len = maxi(1, int(seconds * 1e6))
	_shake_until = now() + _shake_len
	_shake_dir = dir.normalized() if dir.length() > 0.01 else Vector3.ZERO


func stopped() -> bool:
	return now() < _stop_until


func _apply() -> void:
	var t := now()
	var s := draw_slowmo
	if t < _slow_until:
		s = minf(s, _slow_scale)
	if t < _stop_until:
		s = STOP_SCALE
	Engine.time_scale = s


func _process(_d: float) -> void:
	_apply()
	if rig == null:
		return
	var t := now()
	if t < _shake_until:
		var k := float(_shake_until - t) / float(_shake_len)   # 1 to 0.
		var ph := float(t) * 1e-6
		var n := Vector3(sin(ph * 91.0), 0.0, cos(ph * 77.0)) * 0.6 + Vector3(0, sin(ph * 63.0) * 0.4, 0)
		var kick := _shake_dir * sin(k * PI) * 1.2
		rig.shake_offset = (n + kick) * _shake_amp * k * k
	else:
		rig.shake_offset = Vector3.ZERO


func reset() -> void:
	_stop_until = 0
	_slow_until = 0
	draw_slowmo = 1.0
	Engine.time_scale = 1.0
