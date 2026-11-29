class_name DummySettings
extends Resource
## The cyborg training dummy (live copy: res://settings/dummy.tres).

@export var spawn := Vector3(-1.2, 0.0, 0.6)            ## where the standing dummy stands (and respawns)
@export_range(0.0, 10.0, 0.1) var respawn_delay := 1.5  ## seconds after it is destroyed
@export_range(0.2, 4.0, 0.05) var walk_speed := 1.0     ## the debug WALKER's speed (m / s)
@export_range(0.5, 2.0, 0.05) var hit_scale := 1.2      ## hit circles are this much bigger than the art (generous to the player)
@export_range(0.5, 1.6, 0.05) var size := 1.0           ## whole-model scale
