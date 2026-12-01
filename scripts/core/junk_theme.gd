@tool
class_name JunkTheme
extends Resource
# live copy is res://themes/junkyard.tres

@export_group("Ground")
@export var ground_a := Color(0.57, 0.51, 0.43)
@export var ground_b := Color(0.53, 0.47, 0.40)
@export var dirt := Color(0.48, 0.42, 0.35)
@export var dirt_dark := Color(0.40, 0.34, 0.28)
@export var concrete := Color(0.58, 0.54, 0.49)
@export var outside := Color(0.26, 0.20, 0.16)
# 0 flat, 1 tuned, 2 twice as busy
@export_range(0.0, 2.0, 0.05) var ground_variation := 1.0
@export_range(0.0, 0.2) var sweep := 0.035
@export_range(5.0, 60.0) var ground_variation_scale := 18.0   # metres
@export var damp_tint := Color(0.955, 0.945, 0.94)
@export_range(0.0, 1.0) var damp_amount := 0.25
@export_range(2.0, 30.0) var damp_scale := 9.0
@export var compact_tint := Color(1.025, 1.02, 1.015)
@export_range(0.0, 1.0) var compact_amount := 0.2
@export_range(2.0, 30.0) var compact_scale := 7.0
@export_range(0.0, 0.2) var patch_edge := 0.08
@export var gravel_dark_tint := Color(0.86, 0.84, 0.83)
@export var gravel_light_tint := Color(1.08, 1.07, 1.06)
@export_range(0.0, 1.0) var gravel_density := 0.07
@export_range(0.1, 1.5) var gravel_cell := 0.45   # metres
@export_range(0.01, 0.15) var gravel_size := 0.03   # metres
@export_range(0.0, 1.0) var gravel_light_share := 0.4

@export_group("Junk")
@export var rust_light := Color(0.74, 0.42, 0.22)
@export var rust := Color(0.60, 0.29, 0.15)
@export var rust_dark := Color(0.38, 0.18, 0.11)
@export var oil := Color(0.15, 0.12, 0.10)
@export var rubber := Color(0.13, 0.115, 0.11)
@export var wood := Color(0.66, 0.49, 0.30)
@export var wood_dark := Color(0.46, 0.32, 0.19)
@export var steel := Color(0.46, 0.42, 0.38)
@export var steel_dark := Color(0.24, 0.21, 0.20)
@export var glass_dark := Color(0.13, 0.11, 0.11)
@export var paints := PackedColorArray([
	Color(0.70, 0.55, 0.27), Color(0.56, 0.27, 0.21), Color(0.62, 0.56, 0.45),
	Color(0.47, 0.46, 0.32), Color(0.64, 0.45, 0.30)])
@export var lamp := Color(1.0, 0.86, 0.58)

@export_group("Oil puddles")
@export var oil_core := Color(0.045, 0.04, 0.05)
@export var oil_edge := Color(0.10, 0.085, 0.09)
@export var oil_rim := Color(0.22, 0.155, 0.11)
@export_range(0.0, 0.3) var oil_rim_width := 0.09   # share of the radius
@export_range(0.0, 1.0) var oil_sheen := 0.55
@export_range(0.05, 0.6) var oil_sheen_width := 0.26
@export var oil_glint := Color(0.86, 0.84, 0.80)
@export_range(0.0, 1.0) var oil_glint_strength := 0.85

@export_group("Goo and slash")
@export var goo := Color(0.42, 1.0, 0.24)
@export var goo_dark := Color(0.10, 0.42, 0.08)
@export_range(0.0, 6.0) var goo_glow := 1.6
@export var slash_trail := Color(0.20, 0.42, 1.0)
@export var slash_core := Color(0.80, 0.90, 1.0)
@export var dummy_body := Color(0.80, 0.78, 0.74)
@export var dummy_metal := Color(0.36, 0.38, 0.42)
@export var dummy_paint := Color(0.94, 0.55, 0.18)

@export_group("Accent and player")
@export var accent := Color(0.12, 0.86, 0.80)   # the one odd colour, visor + ui
@export var robot_body := Color(0.90, 0.86, 0.78)
@export var robot_dark := Color(0.22, 0.20, 0.20)

@export_group("Sun and sky")
@export_range(5.0, 89.0) var sun_elevation := 64.0
@export_range(-180.0, 180.0) var sun_azimuth := -35.0   # 0 north, -90 west
@export var sun_color := Color(1.0, 0.88, 0.74)
@export_range(0.0, 6.0) var sun_energy := 2.0   # outline off
@export_range(0.0, 6.0) var sun_energy_toon := 0.98   # outline on
@export_range(0.0, 6.0) var shadow_blur := 2.6
@export_range(0.0, 1.0) var shadow_opacity := 0.7
@export_range(20.0, 80.0) var shadow_distance := 40.0
@export var ambient_color := Color(0.54, 0.42, 0.45)   # wine brown, never grey
@export_range(0.0, 3.0) var ambient_energy := 0.86
@export var background := Color(0.07, 0.055, 0.05)

@export_group("Fog")
@export var fog_enabled := false
@export var fog_color := Color(0.62, 0.45, 0.33)
@export_range(0.0, 0.1) var fog_density := 0.006

@export_group("Look")
@export var outline_enabled := true
@export var outline_color := Color(0.06, 0.045, 0.045)
@export_range(0.0, 0.12, 0.001) var outline_width := 0.03   # metres, 0.03 = ~2px
@export_range(0.0, 0.3) var face_jitter := 0.05
@export_range(0.0, 1.0) var ao_strength := 0.38
@export_range(0.0, 1.5) var vignette := 0.5


static var _default: JunkTheme


static func get_default() -> JunkTheme:
	if _default == null:
		_default = load("res://themes/junkyard.tres") as JunkTheme
		if _default == null:
			_default = JunkTheme.new()
	return _default


func paint(rng: RandomNumberGenerator) -> Color:
	if paints.is_empty():
		return rust
	return paints[rng.randi() % paints.size()]


static func vary(c: Color, rng: RandomNumberGenerator, v := 0.07, h := 0.012) -> Color:
	var hh := wrapf(c.h + rng.randf_range(-h, h), 0.0, 1.0)
	var ss := clampf(c.s * rng.randf_range(0.9, 1.08), 0.0, 1.0)
	var vv := clampf(c.v * (1.0 + rng.randf_range(-v, v)), 0.0, 1.0)
	return Color.from_hsv(hh, ss, vv)
