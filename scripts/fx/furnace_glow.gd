class_name FurnaceGlow
extends Node3D
# makes a furnace mouth breathe: the light and the hot glow flicker like fire
# put it on the furnace root, point it at the light and the glowing mouth

@export var light_path: NodePath = ^"Light"
@export var mouth_path: NodePath = ^"Mouth"

@export var base_energy := 2.2      # light strength when calm
@export var flicker := 0.6          # how much it jumps around
@export var speed := 7.0            # how fast it flickers
@export var hot := Color(1.0, 0.45, 0.12)

var _light: OmniLight3D
var _mat: StandardMaterial3D
var _t := 0.0
var _seed := 0.0


func _ready() -> void:
	_light = get_node_or_null(light_path) as OmniLight3D
	_seed = randf() * 100.0   # so two furnaces never flicker in sync

	# own copy of the glow material, so each furnace flickers on its own
	var mouth := get_node_or_null(mouth_path) as GeometryInstance3D
	if mouth != null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.albedo_color = hot
		mouth.material_override = _mat


func _process(delta: float) -> void:
	_t += delta * speed

	# two slow waves plus a fast one feels more like fire than plain noise
	var wave := sin(_t + _seed) * 0.5 + sin(_t * 2.3 + _seed * 1.7) * 0.3 + sin(_t * 7.1) * 0.2
	var k := 1.0 + wave * flicker

	if _light != null:
		_light.light_energy = base_energy * k
	if _mat != null:
		_mat.albedo_color = hot * clampf(0.85 + wave * 0.25, 0.6, 1.2)
