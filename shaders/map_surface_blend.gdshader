shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Wall and floor decals (stains, chipped plaster, posters, ivy): the same baked light as the wall behind them.
#define BLEND
#include "res://shaders/map_surface.gdshaderinc"
