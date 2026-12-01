class_name ComboSystem
extends Node
# detects combos: two powers within WINDOW seconds (COMBOS), or three in a row, each within
# WINDOW of the one before (TRIPLES, checked first). Fires a bonus burst.

const WINDOW := 3.0

const TRIPLES := {
	"TimeStop+ShadowStep+WarpStrike": "Zero Hour",
	"Berserker+ChainLightning+GroundSlam": "Thunder God",
}

const COMBOS := {
	"TimeStop+WarpStrike": "Ghost Strike",
	"BlackHole+GroundSlam": "Crush",
	"ChainLightning+VoidPull": "Storm Vortex",
	"Berserker+GroundSlam": "Rage Slam",
	"ShadowStep+ChainLightning": "Shadow Bolt",
	"Nuke+BlackHole": "Singularity",
	"Shield+VoidPull": "Iron Maiden",
}

const COMBO_COLORS := {
	"Ghost Strike": Color(0.7, 0.4, 1.0),
	"Crush": Color(1.0, 0.6, 0.2),
	"Storm Vortex": Color(0.4, 0.9, 1.0),
	"Rage Slam": Color(1.0, 0.2, 0.15),
	"Shadow Bolt": Color(0.5, 0.3, 1.0),
	"Singularity": Color(1.0, 1.0, 1.0),
	"Iron Maiden": Color(0.4, 0.85, 1.0),
	"Zero Hour": Color(0.85, 0.95, 1.0),
	"Thunder God": Color(0.5, 0.85, 1.0),
}

signal combo_landed(combo_name: String)

@export var combo_sound: AudioStream   # optional, plays when any combo lands (empty = silent)

## remember every combo ever found between sessions (tests turn this off)
@export var keep_found := true
const SAVE_PATH := "user://powers_sandbox.cfg"   # shared with RushMode and PowerTuning

var combos_fired := 0   # shown in the help panel
var landed := {}        # combo name -> true once landed this session (help panel checklist)
var found_ever := {}    # combo name -> true once landed in any session (the combo challenge uses it)
var _last_power := ""
var _last_time := 0.0
var _prev_power := ""   # the one before _last_power, for three-power combos
var _prev_time := 0.0


func _ready() -> void:
	for c in get_parent().get_children():
		if c is Power:
			c.activated.connect(_on_activated.bind(c.name))
	if keep_found:
		var cfg := ConfigFile.new()
		if cfg.load(SAVE_PATH) == OK:
			for combo_name in cfg.get_value("combos", "found", PackedStringArray()):
				found_ever[String(combo_name)] = true


# FORGET FOUND COMBOS in the TOOLS panel: start the combo challenge over (this session's checklist stays)
func reset_found() -> void:
	found_ever.clear()
	_save_found()
	var cc := get_parent().get_node_or_null("ComboChallenge") as ComboChallenge
	if cc != null and cc.on:
		cc.pick_next()
		cc.refresh()


func _save_found() -> void:
	if not keep_found:
		return
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)   # keep the rush best and the layout in the same file
	cfg.set_value("combos", "found", PackedStringArray(found_ever.keys()))
	cfg.save(SAVE_PATH)


func _on_activated(power_name: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var chained := _last_power != "" and now - _last_time <= WINDOW
	var chained3 := chained and _prev_power != "" and _last_time - _prev_time <= WINDOW

	var triple_key := _prev_power + "+" + _last_power + "+" + power_name
	var pair_key := _last_power + "+" + power_name
	if chained3 and triple_key in TRIPLES:
		_landed(TRIPLES[triple_key], 4.0)   # three in a row is worth four kills on the overdrive meter
		_flash_buttons(triple_key.split("+"))
		_fire(TRIPLES[triple_key])
	elif chained and pair_key in COMBOS:
		_landed(COMBOS[pair_key], 2.0)   # a combo is worth two kills on the overdrive meter
		_flash_buttons(pair_key.split("+"))
		_fire(COMBOS[pair_key])

	_prev_power = _last_power
	_prev_time = _last_time
	_last_power = power_name
	_last_time = now


# power node names that would land a combo if used next (pairs after the last power,
# plus the third power of a three-in-a-row). The combo bar and the button glow both use this.
func next_options() -> Array[String]:
	var out: Array[String] = []
	for option in next_combos():
		if not out.has(option[0]):
			out.append(option[0])
	return out


# same, with the combo each one would land: [[power node name, combo name], ...]
func next_combos() -> Array:
	var out := []
	for k in COMBOS:
		var pair := String(k).split("+")
		if pair[0] == _last_power:
			out.append([pair[1], COMBOS[k]])
	for k in TRIPLES:
		var t := String(k).split("+")
		if t[0] == _prev_power and t[1] == _last_power:
			out.append([t[2], TRIPLES[k]])
	return out


# the buttons of the powers that made the combo flash gold together
func _flash_buttons(power_names: PackedStringArray) -> void:
	for pn in power_names:
		var p := get_parent().get_node_or_null(pn) as Power
		if p == null or p.btn == null:
			continue
		var bg := p.btn.get_node_or_null("BG") as ColorRect
		if bg == null:
			continue
		var tw := create_tween()
		tw.tween_property(bg, "color", Color(1.0, 0.85, 0.25, 0.95), 0.06)
		tw.tween_property(bg, "color", Color(0.1, 0.07, 0.05, 0.78), 0.45)


func _landed(combo_name: String, overdrive_kills: float) -> void:
	combos_fired += 1
	landed[combo_name] = true
	if not found_ever.has(combo_name):
		found_ever[combo_name] = true
		_save_found()
	Power.play_once(self, combo_sound)
	var od := get_parent().get_node_or_null("Overdrive") as Overdrive
	if od != null:
		od.add_charge(overdrive_kills)
	combo_landed.emit(combo_name)


func _fire(combo_name: String) -> void:
	var scene := Power.scene_of(self)
	var spawner := scene.get_node_or_null("Dummies") as DummySpawner
	var player := scene.get_node_or_null("Player") as Player
	var juice := scene.get_node_or_null("Slash/Juice") as Juice
	if spawner == null or player == null:
		return

	_show_label(combo_name)
	_ring_burst(player.global_position, COMBO_COLORS.get(combo_name, Color.WHITE))
	if juice != null:
		juice.shake(0.45, 0.6)

	match combo_name:
		"Ghost Strike":
			# TimeStop then WarpStrike: execute every frozen enemy in 15 m
			for e in spawner.all():
				if not e.alive:
					continue
				var d := e.global_position.distance_to(player.global_position)
				if d > 15.0:
					continue
				var dir := (e.global_position - player.global_position).normalized()
				e.apply_cut(["torso", "head"], dir + Vector3.UP * 0.4, 2.2)

		"Crush":
			# BlackHole then GroundSlam: slam anything nearby regardless of range
			for e in spawner.all():
				if not e.alive:
					continue
				var dir := (e.global_position - player.global_position).normalized()
				e.apply_cut(["torso", "arm_l", "arm_r"], dir + Vector3.UP * 0.3, 1.9)

		"Storm Vortex":
			# ChainLightning then VoidPull: arc through all enemies
			for e in spawner.all():
				if not e.alive:
					continue
				var dir := (e.global_position - player.global_position).normalized()
				e.apply_cut(["head", "arm_l"], dir, 1.6)

		"Rage Slam":
			# Berserker then GroundSlam: massive AOE slam
			for e in spawner.all():
				if not e.alive:
					continue
				var d := e.global_position.distance_to(player.global_position)
				if d > 9.0:
					continue
				var dir := (e.global_position - player.global_position).normalized()
				e.apply_cut(["torso", "head", "arm_l", "arm_r"], dir + Vector3.UP * 0.5, 2.6)

		"Shadow Bolt":
			# ShadowStep then ChainLightning: arc bolt through all visited enemies
			for e in spawner.all():
				if not e.alive:
					continue
				var dir := (e.global_position - player.global_position).normalized()
				e.apply_cut(["arm_l", "arm_r"], dir, 1.4)

		"Singularity":
			# Nuke then BlackHole: wipe everything on screen
			for e in spawner.all():
				if not e.alive:
					continue
				var dir := (e.global_position - player.global_position).normalized()
				e.apply_cut(["torso", "head", "arm_l", "arm_r"], dir + Vector3.UP * 0.8, 2.6)

		"Iron Maiden":
			# Shield then VoidPull: wait for the pull to finish, then everything dragged into the shield shatters
			await get_tree().create_timer(0.85, true, false, true).timeout
			if not is_instance_valid(player):
				return
			for e in spawner.all():
				var flat := e.global_position - player.global_position
				flat.y = 0.0
				if flat.length() <= 3.0:
					e.apply_cut(["torso", "head", "arm_l", "arm_r"], flat.normalized() + Vector3.UP * 0.6, 2.4)
			_ring_burst(player.global_position, COMBO_COLORS["Iron Maiden"])

		"Zero Hour":
			# TimeStop, ShadowStep, WarpStrike: every robot on the map shatters at once in slow motion
			if juice != null:
				juice.slowmo(0.3, 0.8)
			for e in spawner.all():
				var dir := (e.global_position - player.global_position).normalized()
				e.apply_cut(["torso", "head", "arm_l", "arm_r"], dir + Vector3.UP * 0.7, 2.6)

		"Thunder God":
			# Berserker, ChainLightning, GroundSlam: a bolt from hinge to every robot, all of them shatter
			var bolt := get_parent().get_node_or_null("ChainLightning") as ChainLightningPower
			for e in spawner.all():
				if bolt != null:
					bolt._arc(player.global_position, e.global_position)   # reuse the bolt's jagged arc
				var dir := (e.global_position - player.global_position).normalized()
				e.apply_cut(["torso", "head", "arm_l", "arm_r"], dir + Vector3.UP * 0.5, 2.4)


# flat ring of sparks racing outward along the ground from hinge
func _ring_burst(pos: Vector3, col: Color) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = Power.fx_amount(64)
	p.lifetime = 0.6
	p.explosiveness = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.5
	p.emission_ring_inner_radius = 0.4
	p.emission_ring_height = 0.0
	p.direction = Vector3(1, 0, 0)
	p.spread = 180.0
	p.flatness = 1.0   # keep every spark in the ground plane
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 9.0
	p.initial_velocity_max = 12.0
	p.damping_min = 8.0
	p.damping_max = 10.0
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.15
	p.color = col
	Power.scene_of(self).add_child(p)
	p.global_position = pos + Vector3.UP * 0.3
	get_tree().create_timer(1.0, true, false, true).timeout.connect(p.queue_free)


func _show_label(combo_name: String) -> void:
	var hud := Power.scene_of(self).get_node_or_null("HUD") as Node
	if hud == null:
		return
	var layer := hud.get_node_or_null("Controls") as CanvasLayer
	if layer == null:
		return

	var lbl := Label.new()
	lbl.text = "COMBO: " + combo_name.to_upper()
	lbl.set_anchors_preset(Control.PRESET_CENTER)
	lbl.offset_top = -60.0
	lbl.offset_bottom = 0.0
	lbl.add_theme_font_size_override("font_size", 38)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	lbl.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.0))
	lbl.add_theme_constant_override("outline_size", 9)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(lbl)

	# scale punch then fade
	lbl.scale = Vector2(1.4, 1.4)
	var tw := create_tween()
	tw.tween_property(lbl, "scale", Vector2(1.0, 1.0), 0.1)
	tw.tween_interval(0.8)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.5)
	tw.tween_callback(lbl.queue_free)
