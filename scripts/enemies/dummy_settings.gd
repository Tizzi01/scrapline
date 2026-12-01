class_name DummySettings
extends Resource
# live copy is settings/dummy.tres

@export var spawn := Vector3(-1.2, 0.0, 0.6)
@export_range(0.0, 10.0, 0.1) var respawn_delay := 1.5
@export_range(0.2, 4.0, 0.05) var walk_speed := 1.0     # m/s
@export_range(0.5, 2.0, 0.05) var hit_scale := 1.2      # hit circles vs the art, generous
@export_range(0.5, 1.6, 0.05) var size := 1.0
