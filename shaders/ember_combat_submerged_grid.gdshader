shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_back, blend_mix;

#define EMBER_GRID_OPAQUE_DEPTH
#include "res://shaders/ember_combat_surface_grid_body.gdshaderinc"
