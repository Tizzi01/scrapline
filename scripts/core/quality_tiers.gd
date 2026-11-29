class_name QualityTiers
extends Resource
# The 3 render quality levels (settings/quality.tres), each array is [LOW, MED, HIGH].
# Quality.gd applies a level, AUTO picks one from the measured fps.

## 3D resolution share, keep 1.0 (below 1 costs frames on web).
@export var render_scale := PackedFloat32Array([1.0, 1.0, 1.0])
@export var max_mpix := PackedFloat32Array([99.0, 99.0, 99.0])  ## 3D pixel cap (millions), only if scale < 1.
@export var max_dpr := PackedFloat32Array([1.0, 1.0, 1.5])      ## Web: canvas pixel ratio cap (min 1).
@export var msaa := PackedInt32Array([0, 1, 1])                  ## 0 = off, 1 = 2x.
@export var shadow_size := PackedInt32Array([1024, 2048, 4096])  ## Sun shadow map (px).
@export var shadow_filter := PackedInt32Array([0, 1, 3])         ## 0 hard .. 5 ultra soft.
@export var max_debris := PackedInt32Array([6, 10, 18])          ## Cut parts at once (oldest go first).
@export var max_splats := PackedInt32Array([12, 22, 36])         ## Goo splats on the ground at once.
@export var goo_scale := PackedFloat32Array([0.5, 0.75, 1.0])    ## Goo drops per burst (x).
@export var drip := PackedInt32Array([0, 6, 10])                 ## Goo drops from a flying part (0 = none).
@export_range(0, 2) var web_start := 1                           ## AUTO starts here on the web (1 = MED).
@export_range(0, 2) var native_start := 2                        ## ... and on phones / PC builds.
@export var down_fps := 45.0                                     ## AUTO: below this average, one level down.
@export var up_fps := 57.0                                       ## AUTO: at or above this, try one up once.
@export var sample_time := 2.5                                   ## AUTO: seconds per FPS sample.
