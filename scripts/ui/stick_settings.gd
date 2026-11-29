class_name StickSettings
extends Resource
# Joystick sizes, live copy is res://settings/stick.tres.

@export_range(30.0, 120.0) var radius_dp := 60.0       ## Base radius (1 dp is about 2.62 px).
@export_range(10.0, 60.0) var knob_dp := 24.0          ## Knob radius.
@export var offset_dp := Vector2(34.0, 52.0)            ## Gap from left / bottom safe edges to the base.
@export_range(0.0, 0.5) var dead_zone := 0.12           ## Share of the radius that does nothing.
@export_range(0.3, 1.0) var full_at := 0.75             ## Full speed at this share of the radius.
@export_range(1.0, 3.0) var grab_mult := 1.9            ## Touch within this many radii grabs the stick.
