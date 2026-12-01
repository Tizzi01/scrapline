class_name MoveTuning
extends Resource
# live copy is res://settings/move.tres

@export var speed := 5.0   # m/s
@export var accel_time := 0.10   # seconds to 90%
@export var stop_time := 0.12   # seconds to 10%
@export var turn_grip := 1.6   # extra grip when reversing
@export var turn_rate := 16.0
@export var push_strength := 12.0   # barrels and tyres
