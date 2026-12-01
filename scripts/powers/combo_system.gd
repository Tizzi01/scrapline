class_name ComboSystem
extends Node
# detects two-power combos fired within WINDOW seconds and fires a bonus burst

const WINDOW := 3.0

const COMBOS := {
	"TimeStop+WarpStrike": "Ghost Strike",
	"BlackHole+GroundSlam": "Crush",
	"ChainLightning+VoidPull": "Storm Vortex",
	"Berserker+GroundSlam": "Rage Slam",
	"ShadowStep+ChainLightning": "Shadow Bolt",
	"Nuke+BlackHole": "Singularity",
}

var _last_power := ""
var _last_time := 0.0


func _ready() -> void:
	for c in get_parent().get_children():
		if c is Power:
			c.activated.connect(_on_activated.bind(c.name))


func _on_activated(power_name: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _last_power != "" and now - _last_time <= WINDOW:
		var combo_key := _last_power + "+" + power_name
		if combo_key in COMBOS:
			_fire(COMBOS[combo_key])
	_last_power = power_name
	_last_time = now


func _fire(combo_name: String) -> void:
	var scene := get_tree().current_scene
	var spawner := scene.get_node_or_null("Dummies") as DummySpawner
	var player := scene.get_node_or_null("Player") as Player
	var juice := scene.get_node_or_null("Slash/Juice") as Juice
	if spawner == null or player == null:
		return

	_show_label(combo_name)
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
				e.apply_cut(["torso", "l_arm", "r_arm"], dir + Vector3.UP * 0.3, 1.9)

		"Storm Vortex":
			# ChainLightning then VoidPull: arc through all enemies
			for e in spawner.all():
				if not e.alive:
					continue
				var dir := (e.global_position - player.global_position).normalized()
				e.apply_cut(["head", "l_arm"], dir, 1.6)

		"Rage Slam":
			# Berserker then GroundSlam: massive AOE slam
			for e in spawner.all():
				if not e.alive:
					continue
				var d := e.global_position.distance_to(player.global_position)
				if d > 9.0:
					continue
				var dir := (e.global_position - player.global_position).normalized()
				e.apply_cut(["torso", "head", "l_arm", "r_arm"], dir + Vector3.UP * 0.5, 2.6)

		"Shadow Bolt":
			# ShadowStep then ChainLightning: arc bolt through all visited enemies
			for e in spawner.all():
				if not e.alive:
					continue
				var dir := (e.global_position - player.global_position).normalized()
				e.apply_cut(["l_arm", "r_arm"], dir, 1.4)

		"Singularity":
			# Nuke then BlackHole: wipe everything on screen
			for e in spawner.all():
				if not e.alive:
					continue
				var dir := (e.global_position - player.global_position).normalized()
				e.apply_cut(["torso", "head", "l_arm", "r_arm"], dir + Vector3.UP * 0.8, 2.6)


func _show_label(combo_name: String) -> void:
	var hud := get_tree().current_scene.get_node_or_null("HUD") as Node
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
