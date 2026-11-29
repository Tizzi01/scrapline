class_name StickSettings
extends Resource
## The joystick (live copy: res://settings/stick.tres). The base is FIXED in the bottom-left corner.
## (inside the safe area); only the knob moves, inside the base.

@export_range(30.0, 120.0) var radius_dp := 60.0       ## Base radius (1 dp = about 2.62 px in the 1080 wide layout).
@export_range(10.0, 60.0) var knob_dp := 24.0          ## Knob radius.
@export var offset_dp := Vector2(34.0, 52.0)            ## Gap from the left / bottom safe-area edges to the base edge.
@export_range(0.0, 0.5) var dead_zone := 0.12           ## Share of the radius that does nothing.
@export_range(0.3, 1.0) var full_at := 0.75             ## Full speed at this share of the radius.
@export_range(1.0, 3.0) var grab_mult := 1.9            ## A touch within this many radii of the base centre grabs the stick.
