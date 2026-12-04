class_name BerserkerPower
extends Power
# for 7 seconds every slash is a heavy cut: injects itself into slasher via a flag on player

@export var duration: float = 7.0

var _overlay: ColorRect = null
var _aura: CPUParticles3D = null
var _ends_at := 0.0   # real seconds; using rage again while active just extends this


func _ready() -> void:
	label = "RAGE"
	description = "for 7 seconds every slash hits twice as hard"
	max_note = "rage lasts 3 seconds longer"
	cooldown_time = 20.0
	key = 7


func on_maxed() -> void:
	duration += 3.0   # MAX: rage lasts 3 seconds longer


func _activate(ctx: Dictionary) -> void:
	var player := ctx.get("player") as Player
	var juice := ctx.get("juice") as Juice
	if player == null:
		return

	if juice != null:
		juice.shake(0.3, 0.3)

	_ends_at = _now() + duration
	get_tree().create_timer(duration, true, false, true).timeout.connect(_end.bind(player))

	# already raging (overdrive lets you spam it): only the end time moves
	if player.has_meta("berserker_active"):
		return

	# set a flag on the player node so slasher can read it
	player.set_meta("berserker_active", true)
	_show_overlay()
	_show_aura(player)
	_tint(player, true)


# untyped on purpose: this runs from a 7 s timer and hinge may be freed by then (scene change)
func _end(player) -> void:
	# an older timer firing while a newer rage is still running
	if _now() < _ends_at - 0.05:
		return
	if is_instance_valid(player):
		player.remove_meta("berserker_active")
		_tint(player, false)
	_hide_overlay()
	_hide_aura()


# hinge himself glows red while raging (an overlay, his own materials stay untouched)
var _rage_mat: StandardMaterial3D = null


func _tint(player: Node, on: bool) -> void:
	if _rage_mat == null:
		_rage_mat = StandardMaterial3D.new()
		_rage_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_rage_mat.albedo_color = Color(1.0, 0.15, 0.1, 0.2)
		_rage_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var pivot := player.get_node_or_null("ModelPivot")
	if pivot == null:
		return
	for m in pivot.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if on and mi.material_overlay == null:
			mi.material_overlay = _rage_mat
		elif not on and mi.material_overlay == _rage_mat:
			mi.material_overlay = null


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


# red embers rising off hinge while rage is on
func _show_aura(player: Player) -> void:
	_aura = CPUParticles3D.new()
	_aura.name = "RageAura"
	_aura.amount = Power.fx_amount(24)
	_aura.lifetime = 0.7
	_aura.direction = Vector3.UP
	_aura.spread = 25.0
	_aura.gravity = Vector3(0, 1.5, 0)
	_aura.initial_velocity_min = 0.8
	_aura.initial_velocity_max = 1.6
	_aura.scale_amount_min = 0.05
	_aura.scale_amount_max = 0.1
	_aura.color = Color(1.0, 0.2, 0.1, 0.9)
	_aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_aura.emission_sphere_radius = 0.6
	player.add_child(_aura)
	_aura.position = Vector3(0, 0.8, 0)


func _hide_aura() -> void:
	if _aura == null or not is_instance_valid(_aura):
		return
	# stop emitting, let the last embers finish rising, then remove
	_aura.emitting = false
	get_tree().create_timer(_aura.lifetime + 0.1, true, false, true).timeout.connect(_aura.queue_free)
	_aura = null


func _show_overlay() -> void:
	var layer := Power.fx_layer(self)   # full-screen tint: the HUD's effects layer, under the buttons
	if layer == null:
		return

	_overlay = ColorRect.new()
	_overlay.name = "BerserkerFX"
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.color = Color(0.9, 0.05, 0.05, 0.0)
	layer.add_child(_overlay)

	# pulse red vignette
	var tw := create_tween().set_loops()
	tw.tween_property(_overlay, "color:a", 0.18, 0.4)
	tw.tween_property(_overlay, "color:a", 0.07, 0.4)
	_overlay.set_meta("_tween", tw)


func _hide_overlay() -> void:
	if _overlay == null or not is_instance_valid(_overlay):
		return
	var tw_ref = _overlay.get_meta("_tween", null)
	if tw_ref is Tween:
		(tw_ref as Tween).kill()
	var tw := create_tween()
	tw.tween_property(_overlay, "color:a", 0.0, 0.3)
	tw.tween_callback(_overlay.queue_free)
	_overlay = null
