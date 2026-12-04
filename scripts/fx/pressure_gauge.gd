@tool
class_name PressureGauge
extends CsgLook
# a steam pipe with a dial, stood next to a vent
# the pipe and dial are csg children that CsgLook turns into the toon look
# the needle rests low, then climbs and rattles while the vent hisses
# so the player can read the blast coming before it goes off

@export var vent_path: NodePath   # the SteamVent this dial reads
@export var rest := 0.12          # where the needle sits when the vent is quiet, 0 to 1
@export var shake := 0.05         # how hard it rattles near the top of the hiss
@export var settle := 2.0         # how fast it falls back after a blast, per second
@export var sweep_deg := 240.0    # the full swing of the needle, empty to pinned
@export var glow := 1.4           # how bright the dial lamp gets when the needle is pinned

var pressure := 0.0   # 0 = empty, 1 = pinned at the top

var _vent: SteamVent
var _needle: Node3D
var _glow: OmniLight3D
var _t := 0.0


func _ready() -> void:
	super()
	_needle = get_node_or_null("Needle")
	_glow = get_node_or_null("Glow")
	_paint_needle()
	if _glow != null:
		_glow.light_color = theme_res().accent
		_glow.light_energy = 0.0
	if Engine.is_editor_hint():
		return
	_vent = get_node_or_null(vent_path) as SteamVent
	pressure = rest
	_point(pressure)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	var rattle := 0.0

	if _vent == null or _vent.state == SteamVent.State.IDLE:
		# quiet: sink back down and breathe a little
		pressure = move_toward(pressure, rest, settle * delta)
		rattle = sin(_t * 1.3) * 0.008

	elif _vent.state == SteamVent.State.WARN:
		# the hiss: climb with it, shaking harder the closer it gets
		var k := _vent.warn_progress()
		pressure = maxf(pressure, lerpf(rest, 1.0, k))
		rattle = randf_range(-shake, shake) * k

	else:
		# blasting: pinned, with a buzz
		pressure = 1.0
		rattle = randf_range(-shake, shake) * 0.4

	_point(clampf(pressure + rattle, 0.0, 1.05))

	# the dial lamp comes up with the pressure, so the warning reads in the dark
	if _glow != null:
		var k := clampf((pressure - rest) / (1.0 - rest), 0.0, 1.0)
		_glow.light_energy = glow * k * k


# turns the needle: 0 points down left, 1 points down right, like a real dial
func _point(amount: float) -> void:
	if _needle == null:
		return
	_needle.rotation.z = deg_to_rad(sweep_deg * 0.5 - amount * sweep_deg)


# the needle is the one bit that moves, so it keeps its own flat accent colour
func _paint_needle() -> void:
	var tip := get_node_or_null("Needle/Tip") as CSGShape3D
	if tip == null or tip.material != null:
		return
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = theme_res().accent
	tip.material = m


func vent() -> SteamVent:
	return _vent
