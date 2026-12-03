class_name AttackSettings
extends Resource
# live copy is settings/attack.tres


# robot
@export_range(1.0, 15.0, 0.5) var notice_range := 7.0
@export_range(0.5, 3.0, 0.05) var attack_range := 1.3
@export_range(0.2, 4.0, 0.05) var chase_speed := 1.6
@export_range(0.1, 2.0, 0.05) var windup_time := 0.7      # the tell, longer = easier to dodge
@export_range(0.05, 1.0, 0.01) var swing_time := 0.18
@export_range(0.1, 3.0, 0.05) var recover_time := 0.9
@export_range(0.0, 3.0, 0.1) var cooldown := 0.6
@export_range(1, 6, 1) var max_attackers := 2             # the rest wait their turn

# the player
@export_range(1, 10, 1) var damage := 1
@export_range(1, 10, 1) var max_hp := 5
@export_range(0.0, 3.0, 0.05) var knockback := 1.1
@export_range(0.0, 3.0, 0.05) var invuln_time := 0.8
@export_range(0.0, 5.0, 0.1) var respawn_delay := 1.5
