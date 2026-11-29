class_name QualityTiers
extends Resource
## The three render QUALITY levels (res://settings/quality.tres). Each array holds [LOW, MED, HIGH].
## Quality (scripts/core/quality.gd) applies a level; AUTO picks one from the measured FPS.

@export var render_scale := PackedFloat32Array([0.6, 0.72, 1.0])   ## 3D resolution share (the UI stays sharp).
@export var max_mpix := PackedFloat32Array([0.5, 0.85, 2.4])       ## Cap on 3D pixels (millions): a DPR 2 laptop screen is 5 Mpix.
@export var msaa := PackedInt32Array([0, 1, 1])                     ## 0 = off, 1 = 2x.
@export var shadow_size := PackedInt32Array([1024, 2048, 4096])     ## Sun shadow map (px).
@export var shadow_filter := PackedInt32Array([0, 1, 3])            ## 0 hard .. 5 ultra soft (RenderingServer.ShadowQuality).
@export var max_debris := PackedInt32Array([6, 10, 18])             ## Cut parts flying / lying at once (the oldest go first).
@export var max_splats := PackedInt32Array([12, 22, 36])            ## Goo splats on the ground at once.
@export var goo_scale := PackedFloat32Array([0.5, 0.75, 1.0])       ## Goo drops per burst (x).
@export var drip := PackedInt32Array([0, 6, 10])                    ## Goo drops trickling from a flying part (0 = none).
@export_range(0, 2) var web_start := 1                              ## AUTO starts here on the web (1 = MED).
@export_range(0, 2) var native_start := 2                           ## ... and on phones / PC builds.
@export var down_fps := 45.0                                        ## AUTO: below this average, one level down.
@export var up_fps := 57.0                                          ## AUTO: at or above this, try one level up once.
@export var sample_time := 2.5                                      ## AUTO: seconds per FPS sample.
