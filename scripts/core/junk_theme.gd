@tool
class_name JunkTheme
extends Resource
## ONE file re-skins the whole chapter: every colour, the sun, the shadows, the fog and the outline.
## The live copy is res://themes/junkyard.tres. Open it in the Inspector and change any value.
## Props read their colours from here when they build, so a change shows up the next time the scene loads.

@export_group("Ground")
@export var ground_a := Color(0.74, 0.64, 0.50)       ## Dusty ochre, lighter tone.
@export var ground_b := Color(0.69, 0.58, 0.45)       ## Dusty ochre, darker tone.
@export var dirt := Color(0.58, 0.47, 0.37)           ## Dirt patches.
@export var dirt_dark := Color(0.42, 0.32, 0.25)      ## Stains under props, tyre tracks.
@export var concrete := Color(0.60, 0.55, 0.48)       ## Cracked slab pad.
@export var outside := Color(0.26, 0.19, 0.15)        ## Ground beyond the fence (darker frame).

@export_group("Junk")
@export var rust_light := Color(0.74, 0.42, 0.22)
@export var rust := Color(0.60, 0.29, 0.15)
@export var rust_dark := Color(0.38, 0.18, 0.11)
@export var oil := Color(0.15, 0.12, 0.10)           ## Oil black: puddles, tyres.
@export var rubber := Color(0.13, 0.115, 0.11)
@export var wood := Color(0.66, 0.49, 0.30)
@export var wood_dark := Color(0.46, 0.32, 0.19)
@export var steel := Color(0.46, 0.42, 0.38)
@export var steel_dark := Color(0.24, 0.21, 0.20)
@export var glass_dark := Color(0.13, 0.11, 0.11)
## Faded paint for car shells, bales, barrels (all in the warm family).
@export var paints := PackedColorArray([
	Color(0.70, 0.55, 0.27), Color(0.56, 0.27, 0.21), Color(0.62, 0.56, 0.45),
	Color(0.47, 0.46, 0.32), Color(0.64, 0.45, 0.30)])
@export var lamp := Color(1.0, 0.86, 0.58)            ## Light pole lamp glass.

@export_group("Accent and player")
@export var accent := Color(0.12, 0.86, 0.80)         ## The ONE stranger colour (player visor, UI).
@export var robot_body := Color(0.90, 0.86, 0.78)
@export var robot_dark := Color(0.22, 0.20, 0.20)

@export_group("Sun and sky")
@export_range(5.0, 89.0) var sun_elevation := 64.0     ## SUN HEIGHT, degrees above the horizon: high = short soft shadows under elements (CAMERA panel slider).
@export_range(-180.0, 180.0) var sun_azimuth := -35.0  ## Sun direction: 0 = north (top of screen), -90 = west (left). Slightly off top-left so shapes read.
@export var sun_color := Color(1.0, 0.88, 0.74)
@export_range(0.0, 6.0) var sun_energy := 2.0          ## OUTLINE OFF (soft shading).
@export_range(0.0, 6.0) var sun_energy_toon := 0.98    ## OUTLINE ON (toon shading lights every lit face fully).
@export_range(0.0, 6.0) var shadow_blur := 2.6        ## SHADOW SOFTNESS: blur of the shadow edge (CAMERA panel slider).
@export_range(0.0, 1.0) var shadow_opacity := 0.7      ## SHADOW DARKNESS: 1 = full, lower = lighter shadows (the colour stays the ambient wine-brown).
@export_range(20.0, 80.0) var shadow_distance := 40.0  ## Metres of shadow from the camera. FIXED (never follows the camera, no fade), so shadows look the same everywhere.
@export var ambient_color := Color(0.54, 0.42, 0.45)  ## Colour of the shadows (wine-brown, never grey).
@export_range(0.0, 3.0) var ambient_energy := 0.86      ## Fill light on the shadow sides.
@export var background := Color(0.07, 0.055, 0.05)

@export_group("Fog")
@export var fog_enabled := false
@export var fog_color := Color(0.62, 0.45, 0.33)
@export_range(0.0, 0.1) var fog_density := 0.006

@export_group("Look")
@export var outline_enabled := true                    ## Anime-style black outline and toon shading.
@export var outline_color := Color(0.06, 0.045, 0.045)
@export_range(0.0, 0.12, 0.001) var outline_width := 0.03  ## Metres, THE one outline knob (0.03 = about 2 px on a phone at the default camera). Big props get up to 1.25x, small ones down to 0.6x; JunkProp.outline_scale multiplies per prop.
@export_range(0.0, 0.3) var face_jitter := 0.05         ## Per-face value variation (painted dabs).
@export_range(0.0, 1.0) var ao_strength := 0.38         ## How much darker surfaces get near the ground.
@export_range(0.0, 1.5) var vignette := 0.5            ## Dark corners and bottom (kept light so it never crushes the shadows).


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


## A colour nudged a little in value / hue so no two props are the same.
static func vary(c: Color, rng: RandomNumberGenerator, v := 0.07, h := 0.012) -> Color:
	var hh := wrapf(c.h + rng.randf_range(-h, h), 0.0, 1.0)
	var ss := clampf(c.s * rng.randf_range(0.9, 1.08), 0.0, 1.0)
	var vv := clampf(c.v * (1.0 + rng.randf_range(-v, v)), 0.0, 1.0)
	return Color.from_hsv(hh, ss, vv)
