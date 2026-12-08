class_name TimeStopPower
extends Power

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
var _ends_at := 0.0   # stopping again while stopped just extends this
var _ring: Node3D = null
var _player: Node3D = null


func _ready() -> void:
	label = "STOP"
	description = "freeze every robot for 3 seconds, you keep moving"
	max_note = "time stays stopped 1.5 seconds longer"
	cooldown_time = 6.0
	key = 1


func on_maxed() -> void:
	duration += 1.5


func _activate(ctx: Dictionary) -> void:
	# keep the old list, a 2nd stop must still thaw the 1st batch
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node and not _frozen.has(e):
			(e as Node).process_mode = Node.PROCESS_MODE_DISABLED
			_frozen.append(e as Node)
			_set_ice(e as Node, true)

	var scene := ctx.get("scene") as Node
	if scene != null:
		for nm in ["AttackDirector", "WaveDirector"]:
			var n := scene.get_node_or_null(nm)
			if n != null and not _frozen.has(n):
				n.process_mode = Node.PROCESS_MODE_DISABLED
				_frozen.append(n)

	_show_overlay()

	var player := ctx.get("player") as Node3D
	if player != null:
		Power.burst_ring(self, player.global_position, 9.0, Color(0.55, 0.85, 1.0), 0.35)
		_make_ring(player)

	# real time, bypasses time_scale
	_ends_at = Time.get_ticks_msec() / 1000.0 + duration
	get_tree().create_timer(duration, true, false, true).timeout.connect(_thaw.bind(false))


func _thaw(force := true) -> void:
	# older timer, newer stop still running
	if not force and Time.get_ticks_msec() / 1000.0 < _ends_at - 0.05:
		return
	for n in _frozen:
		if is_instance_valid(n):
			n.process_mode = Node.PROCESS_MODE_INHERIT
			_set_ice(n, false)
	_frozen.clear()
	_hide_overlay()
	if _ring != null and is_instance_valid(_ring): _ring.queue_free()
	_ring = null


# a hit flash clears the overlay, put the ice back
func _process(delta: float) -> void:
	super(delta)
	if _ring != null and is_instance_valid(_ring) and _player != null:
		_ring.global_position = _player.global_position
		_ring.get_node("Pivot").rotation.y -= delta * TAU / duration
	for n in _frozen:
		if is_instance_valid(n) and n is CyborgDummy and (n as CyborgDummy).alive:
			_set_ice(n, true)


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

	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FREEZE_SHADER
	_mat.shader = sh
	_overlay.material = _mat

	# first child so it greys the world under the vignette
	layer.add_child(_overlay)
	layer.move_child(_overlay, 0)

	# shader writes COLOR, modulate does nothing, fade the strength
	_fade_tw = create_tween()
	_fade_tw.tween_method(_set_strength.bind(_mat), 0.0, 0.85, 0.18)


func _hide_overlay() -> void:
	if _overlay == null or not is_instance_valid(_overlay):
		return
	if _fade_tw != null and _fade_tw.is_valid():
		_fade_tw.kill()   # or the two fades fight
	var tw := create_tween()
	tw.tween_method(_set_strength.bind(_mat), 0.85, 0.0, 0.3)
	tw.tween_callback(_overlay.queue_free)
	_overlay = null
	_mat = null


# mat bound so it stays alive for the fade
func _set_strength(v: float, mat: ShaderMaterial) -> void:
	if mat != null:
		mat.set_shader_parameter("strength", v)


# julius style clock face on the floor, the hand does one lap per stop
func _make_ring(player: Node3D) -> void:
	_player = player
	if _ring != null and is_instance_valid(_ring): _ring.queue_free()   # stopped twice, one clock
	_ring = Node3D.new()
	_ring.name = "ChronoRing"
	player.get_parent().add_child(_ring)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.7, 0.9, 1.0)
	for i in 12:
		var t := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.05, 0.5 if i % 3 == 0 else 0.3)
		t.mesh = bm
		t.material_override = m
		var a := TAU * i / 12.0
		t.position = Vector3(sin(a) * 3.2, 0.08, cos(a) * 3.2)
		t.rotation.y = a
		_ring.add_child(t)
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	_ring.add_child(pivot)
	var hand := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.08, 0.05, 2.8)
	hand.mesh = hm
	hand.material_override = m
	hand.position = Vector3(0, 0.1, -1.4)
	pivot.add_child(hand)
	_ring.global_position = player.global_position
	_ring.scale = Vector3(0.1, 1.0, 0.1)
	create_tween().tween_property(_ring, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
