class_name MoveTuning
extends Resource
## Player movement values (live copy: res://settings/move.tres).

@export var speed := 5.0              ## metres per second at full stick
@export var accel_time := 0.10        ## seconds to reach 90% of top speed
@export var stop_time := 0.12         ## seconds to drop to 10% after letting go
@export var turn_grip := 1.6          ## extra grip when reversing direction (snappy turns)
@export var turn_rate := 16.0         ## how fast the model turns to face the movement
@export var push_strength := 12.0      ## how hard the player shoves pushable barrels and tyres
