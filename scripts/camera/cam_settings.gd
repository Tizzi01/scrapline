class_name CamSettings
extends Resource
# live copy is res://settings/camera.tres

@export_range(45.0, 90.0) var pitch := 55.0   # 90 = straight down
@export_range(8.0, 45.0) var distance := 19.0
@export_range(15.0, 75.0) var fov := 42.0
@export_range(0.0, 0.6) var smoothing := 0.12   # 0 = locked on
@export var aim_height := 0.8
# pitch, distance, fov, smoothing
@export var presets := {
	"TOP 90": Vector4(90.0, 24.0, 36.0, 0.12),
	"STEEP 70": Vector4(70.0, 22.0, 38.0, 0.12),
	"ARCHERO 55": Vector4(55.0, 19.0, 42.0, 0.12),
}
