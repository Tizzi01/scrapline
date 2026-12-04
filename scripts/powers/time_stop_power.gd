class_name TimeStopPower
extends Power
# freeze all enemies, hinge keeps moving, the world goes cold grey-blue while time is stopped

@export var duration: float = 3.0

const FREEZE_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 cold = vec3(g * 0.8, g * 0.95, g * 1.2);
	COLOR = vec4(mix(c, cold, strength), 1.0);
}
"""

var _overlay: ColorRect = null
var _mat: ShaderMaterial = null
var _fade_tw: Tween = null
var _frozen: Array[Node] = []
var _ends_at := 0.0   # real seconds; stopping time again while stopped just extends this


func _ready() -> void:
	label = "STOP"
	description = "freeze every robot for 3 seconds, you keep moving"
	max_note = "time stays stopped 1.5 seconds longer"
	cooldown_time = 6.0
	key = 1


func on_maxed() -> void:
	duration += 1.5   # MAX: time stays stopped 1.5 seconds longer


func _activate(ctx: Dictionary) -> void:
	# freeze every robot (keep the old list: a second stop while stopped must still thaw the first batch)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node and not _frozen.has(e):
			(e as Node).process_mode = Node.PROCESS_MODE_DISABLED
			_frozen.append(e as Node)
			_set_ice(e as Node, true)

	# also pause the attack director + wave director so timers don't tick
	var scene := ctx.get("scene") as Node
	if scene != null:
		for nm in ["AttackDirector", "WaveDirector"]:
			var n := scene.get_node_or_null(nm)
			if n != null and not _frozen.has(n):
				n.process_mode = Node.PROCESS_MODE_DISABLED
				_frozen.append(n)

	_show_overlay()

	# a cold ring snaps out from hinge the moment time stops
	var player := ctx.get("player") as Node3D
	if player != null:
		Power.burst_ring(self, player.global_position, 9.0, Color(0.55, 0.85, 1.0), 0.35)

	# unfreeze after duration (real time, bypasses time_scale)
	_ends_at = Time.get_ticks_msec() / 1000.0 + duration
	get_tree().create_timer(duration, true, false, true).timeout.connect(_thaw.bind(false))


func _thaw(force := true) -> void:
	# an older timer firing while a newer stop is still running
	if not force and Time.get_ticks_msec() / 1000.0 < _ends_at - 0.05:
		return
	for n in _frozen:
		if is_instance_valid(n):
			n.process_mode = Node.PROCESS_MODE_INHERIT
			_set_ice(n, false)
	_frozen.clear()
	_hide_overlay()


# a hit on a frozen robot flashes its overlay and then clears it, so put the ice back while time is stopped
func _process(delta: float) -> void:
	super(delta)   # Power._process counts down the cooldown
	for n in _frozen:
		if is_instance_valid(n) and n is CyborgDummy and (n as CyborgDummy).alive:
			_set_ice(n, true)


# icy glaze over a frozen robot's meshes (overlay, so its own materials stay untouched)
var _ice_mat: StandardMaterial3D = null


func _set_ice(n: Node, on: bool) -> void:
	if not (n is Node3D):
		return
	if _ice_mat == null:
		_ice_mat = StandardMaterial3D.new()
		_ice_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ice_mat.albedo_color = Color(0.55, 0.85, 1.0, 0.35)
		_ice_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if on and mi.material_overlay == null:
			mi.material_overlay = _ice_mat
		elif not on and mi.material_overlay == _ice_mat:
			mi.material_overlay = null


# full-screen grey-blue overlay so it reads as "time stopped"
func _show_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		return
	var layer := Power.fx_layer(self)
	if layer == null:
		return

	_overlay = ColorRect.new()
	_overlay.name = "TimeStopFX"
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# reads what is already on screen and drains the colour out of it
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FREEZE_SHADER
	_mat.shader = sh
	_overlay.material = _mat

	# in the HUD's effects layer, first child: greys the world under the vignette, and the buttons
	# (a higher layer) stay in colour and readable; still shows in P photo mode
	layer.add_child(_overlay)
	layer.move_child(_overlay, 0)

	# the shader writes COLOR itself, so fade with its strength, not modulate
	# (tween_method + set_shader_parameter works even before the shader's uniforms are listed)
	_fade_tw = create_tween()
	_fade_tw.tween_method(_set_strength.bind(_mat), 0.0, 0.85, 0.18)


func _hide_overlay() -> void:
	if _overlay == null or not is_instance_valid(_overlay):
		return
	if _fade_tw != null and _fade_tw.is_valid():
		_fade_tw.kill()   # stop a fade-in that is still running, or the two fight
	var tw := create_tween()
	tw.tween_method(_set_strength.bind(_mat), 0.85, 0.0, 0.3)
	tw.tween_callback(_overlay.queue_free)
	_overlay = null
	_mat = null


# tween target; the material comes in bound, so it stays alive for the whole fade
func _set_strength(v: float, mat: ShaderMaterial) -> void:
	if mat != null:
		mat.set_shader_parameter("strength", v)
