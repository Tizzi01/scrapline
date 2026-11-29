class_name AttackSettings
extends Resource
# Knobs for robots fighting back (live copy: res://settings/attack.tres).


# Robot.
@export_range(1.0, 15.0, 0.5) var notice_range := 7.0     ## How far away a robot spots Hinge (m).
@export_range(0.5, 3.0, 0.05) var attack_range := 1.3     ## How close it walks before swinging (m).
@export_range(0.2, 4.0, 0.05) var chase_speed := 1.6      ## Walk speed while chasing (m/s).
@export_range(0.1, 2.0, 0.05) var windup_time := 0.7      ## The tell before the hit, longer = easier to dodge (s).
@export_range(0.05, 1.0, 0.01) var swing_time := 0.18     ## The actual hit (s).
@export_range(0.1, 3.0, 0.05) var recover_time := 0.9     ## How long it stays open after swinging (s).
@export_range(0.0, 3.0, 0.1) var cooldown := 0.6          ## Rest before it can wind up again (s).
@export_range(1, 6, 1) var max_attackers := 2             ## How many robots can swing at once, the rest wait their turn.

# Hinge.
@export_range(1, 10, 1) var damage := 1                    ## Hearts lost per hit.
@export_range(1, 10, 1) var max_hp := 5                    ## Hinge's hearts.
@export_range(0.0, 3.0, 0.05) var knockback := 1.1        ## How far Hinge gets shoved (m).
@export_range(0.0, 3.0, 0.05) var invuln_time := 0.8      ## No damage right after a hit (s).
@export_range(0.0, 5.0, 0.1) var respawn_delay := 1.5     ## After Hinge goes down (s).
