class_name QualityTiers
extends Resource
# each array is [LOW, MED, HIGH]

@export var render_scale := PackedFloat32Array([1.0, 1.0, 1.0])   # keep 1.0, below costs frames on web
@export var max_mpix := PackedFloat32Array([99.0, 99.0, 99.0])
@export var max_dpr := PackedFloat32Array([1.0, 1.0, 1.5])
@export var msaa := PackedInt32Array([0, 1, 1])   # 1 = 2x
@export var shadow_size := PackedInt32Array([1024, 2048, 4096])
@export var shadow_filter := PackedInt32Array([0, 1, 3])   # 0 hard .. 5 ultra soft
@export var max_debris := PackedInt32Array([6, 10, 18])
@export var max_splats := PackedInt32Array([12, 22, 36])
@export var goo_scale := PackedFloat32Array([0.5, 0.75, 1.0])
@export var drip := PackedInt32Array([0, 6, 10])
@export_range(0, 2) var web_start := 1
@export_range(0, 2) var native_start := 2
@export var down_fps := 45.0
@export var up_fps := 57.0
@export var sample_time := 2.5
