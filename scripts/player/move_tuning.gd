class_name MoveTuning
extends Resource
## Player movement values (live copy: res://settings/move.tres).

@export var speed := 5.0              ## Metres per second at full stick.
@export var accel_time := 0.10        ## Seconds to reach 90% of top speed.
@export var stop_time := 0.12         ## Seconds to drop to 10% after letting go.
@export var turn_grip := 1.6          ## Extra grip when reversing direction (snappy turns).
@export var turn_rate := 16.0         ## How fast the model turns to face the movement.
@export var push_strength := 12.0      ## How hard the player shoves pushable barrels and tyres.
