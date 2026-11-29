shader_type spatial;
// OUTLINE ON: toon diffuse, like the props
render_mode diffuse_toon, specular_disabled;
#define GROUND_ROUGH 0.25
#include "res://art/shaders/ground.gdshaderinc"
