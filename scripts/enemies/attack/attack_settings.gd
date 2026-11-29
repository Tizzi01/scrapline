class_name AttackSettings
extends Resource
# knobs for robots fighting back (live copy: res://settings/attack.tres)


# robot
@export_range(1.0, 15.0, 0.5) var notice_range := 7.0     ## how far away a robot spots hinge (m)
@export_range(0.5, 3.0, 0.05) var attack_range := 1.3     ## how close it walks before swinging (m)
@export_range(0.2, 4.0, 0.05) var chase_speed := 1.6      ## walk speed while chasing (m/s)
@export_range(0.1, 2.0, 0.05) var windup_time := 0.7      ## the tell before the hit, longer = easier to dodge (s)
@export_range(0.05, 1.0, 0.01) var swing_time := 0.18     ## the actual hit (s)
@export_range(0.1, 3.0, 0.05) var recover_time := 0.9     ## how long it stays open after swinging (s)
@export_range(0.0, 3.0, 0.1) var cooldown := 0.6          ## rest before it can wind up again (s)
@export_range(1, 6, 1) var max_attackers := 2             ## how many robots can swing at once, the rest wait their turn

# hinge
@export_range(1, 10, 1) var damage := 1                    ## hearts lost per hit
@export_range(1, 10, 1) var max_hp := 5                    ## hinge's hearts
@export_range(0.0, 3.0, 0.05) var knockback := 1.1        ## how far hinge gets shoved (m)
@export_range(0.0, 3.0, 0.05) var invuln_time := 0.8      ## no damage right after a hit (s)
@export_range(0.0, 5.0, 0.1) var respawn_delay := 1.5     ## after hinge goes down (s)
