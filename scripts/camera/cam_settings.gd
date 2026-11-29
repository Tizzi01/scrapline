class_name CamSettings
extends Resource
## Camera values (live copy: res://settings/camera.tres). The debug panel changes them at runtime.

@export_range(45.0, 90.0) var pitch := 55.0          ## Degrees down from horizontal (90 = straight down). Default = ARCHERO 55.
@export_range(8.0, 45.0) var distance := 19.0        ## Metres from the player along the view line.
@export_range(15.0, 75.0) var fov := 42.0            ## Vertical field of view, degrees.
@export_range(0.0, 0.6) var smoothing := 0.12        ## Follow lag in seconds (0 = locked to the player).
@export var aim_height := 0.8                        ## The point on the player the camera looks at.
## Preset name to Vector4(pitch, distance, fov, smoothing).
@export var presets := {
	"TOP 90": Vector4(90.0, 24.0, 36.0, 0.12),
	"STEEP 70": Vector4(70.0, 22.0, 38.0, 0.12),
	"ARCHERO 55": Vector4(55.0, 19.0, 42.0, 0.12),
}
