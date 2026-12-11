shader_type spatial;
// Depth-only first pass of a solid-looking hologram: writes the figure's depth and no colour,
// so the additive holo.gdshader pass after it (its next_pass) lights only the front-most
// surface. Same reveal and glitch as the lit pass (holo_common.gdshaderinc).
render_mode unshaded, blend_add, depth_draw_always, cull_back, shadows_disabled, specular_disabled;

#include "res://addons/openui/world3d/themes/scifi/shaders/holo_common.gdshaderinc"

void fragment() {
	if (reveal_height() > reveal_cut()) discard;
	ALBEDO = vec3(0.0);
}
