@tool
class_name JunkTheme
extends Resource
## ONE file re-skins the whole chapter: every colour, the sun, the shadows, the fog and the outline.
## The live copy is res://themes/junkyard.tres. Open it in the Inspector and change any value.
## Props read their colours from here when they build, so a change shows up the next time the scene loads.

@export_group("Ground")
@export var ground_a := Color(0.56, 0.43, 0.30)       ## Dusty ochre-brown, lighter tone (the big slow variation).
@export var ground_b := Color(0.50, 0.38, 0.27)       ## Dusty ochre-brown, darker tone.
@export var dirt := Color(0.45, 0.34, 0.25)           ## Dirt patches (decals, puddle halos).
@export var dirt_dark := Color(0.31, 0.22, 0.16)      ## Stains under props, tyre tracks.
@export var concrete := Color(0.55, 0.50, 0.44)       ## Cracked slab pad.
@export var outside := Color(0.24, 0.17, 0.13)        ## Ground beyond the fence (darker frame).
@export_range(5.0, 60.0) var ground_variation_scale := 22.0  ## Metres across one light / dark sweep of ground_a / ground_b.
## The ground SHADER (art/shaders/ground.gdshaderinc) paints crisp shapes on top, in world space,.
## So the floor reads well even when the camera sees nothing else. Tints multiply the ground colour.
@export var damp_tint := Color(0.80, 0.76, 0.74)      ## Darker damp patches (multiplies the ground).
@export_range(0.0, 1.0) var damp_amount := 0.30       ## How much of the floor is damp (0 = none).
@export_range(2.0, 30.0) var damp_scale := 7.5        ## Metres across one damp patch.
@export var compact_tint := Color(1.09, 1.06, 1.02)   ## Compacted, trodden dirt: a touch lighter, fewer pebbles.
@export_range(0.0, 1.0) var compact_amount := 0.26
@export_range(2.0, 30.0) var compact_scale := 5.5
@export_range(0.005, 0.2) var patch_edge := 0.025     ## Patch edge softness (small = crisp painted edge).
@export var gravel_dark_tint := Color(0.60, 0.56, 0.54)   ## Dark pebbles (multiplies the ground).
@export var gravel_light_tint := Color(1.30, 1.24, 1.16)  ## Light pebbles (with a small dark shadow under them).
@export_range(0.0, 1.0) var gravel_density := 0.32    ## Share of gravel cells that hold a pebble.
@export_range(0.1, 1.5) var gravel_cell := 0.34       ## Metres between pebbles.
@export_range(0.01, 0.15) var gravel_size := 0.042    ## Pebble radius, metres.
@export_range(0.0, 1.0) var gravel_light_share := 0.35 ## Share of pebbles that are light.

@export_group("Junk")
@export var rust_light := Color(0.74, 0.42, 0.22)
@export var rust := Color(0.60, 0.29, 0.15)
@export var rust_dark := Color(0.38, 0.18, 0.11)
@export var oil := Color(0.15, 0.12, 0.10)           ## Oil black: tyres, the oil slot on props.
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

@export_group("Oil puddles")
## Art/shaders/oil.gdshader: glossy dark oil, a thin rainbow sheen at the edge, one stylised glint.
@export var oil_core := Color(0.045, 0.04, 0.05)      ## Puddle centre.
@export var oil_edge := Color(0.10, 0.085, 0.09)      ## Puddle edge (just inside the sheen).
@export var oil_rim := Color(0.22, 0.155, 0.11)       ## Thin wet-dirt ring around the oil.
@export_range(0.0, 0.3) var oil_rim_width := 0.09     ## Rim width, share of the radius.
@export_range(0.0, 1.0) var oil_sheen := 0.55         ## Rainbow sheen strength at the edge.
@export_range(0.05, 0.6) var oil_sheen_width := 0.26  ## Sheen band width, share of the radius.
@export var oil_glint := Color(0.86, 0.84, 0.80)      ## The highlight sliver (sky reflection).
@export_range(0.0, 1.0) var oil_glint_strength := 0.85

@export_group("Goo and slash")
@export var goo := Color(0.42, 1.0, 0.24)             ## Glowing green goo (cartoony, never gore).
@export var goo_dark := Color(0.10, 0.42, 0.08)       ## Goo splats on the ground, darker edge.
@export_range(0.0, 6.0) var goo_glow := 1.6           ## Emission strength of the goo.
@export var slash_trail := Color(0.20, 0.42, 1.0)     ## The blade trail: HINGE's cobalt accent.
@export var slash_core := Color(0.80, 0.90, 1.0)      ## Bright inner edge of the trail.
@export var dummy_body := Color(0.80, 0.78, 0.74)     ## The cyborg dummy: pale plating.
@export var dummy_metal := Color(0.36, 0.38, 0.42)    ## Its joints and frame.
@export var dummy_paint := Color(0.94, 0.55, 0.18)    ## Its stripe and bulb (training dummy orange).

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
