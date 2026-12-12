shader_type spatial;
// Projected hologram: fresnel shell, a key-lit fill that keeps a real model's form readable,
// world-space scanlines, a slow bright sweep, frame flicker, a bottom-to-top materialize line
// and a glitch that slices the mesh sideways. Additive, unshaded; works in Forward+ and
// Compatibility. Paired with holo_depth.gdshader (as its next_pass) a figure only shows its
// front-most surface instead of every overlapping layer.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, specular_disabled;

#include "res://addons/openui_world/themes/scifi/shaders/holo_common.gdshaderinc"

uniform vec4 tint : source_color = vec4(0.247, 0.878, 0.91, 1.0);
uniform vec4 edge_tint : source_color = vec4(0.86, 0.97, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float body = 0.16;          // how much the faces fill in, not just the rim
uniform float fresnel_power = 2.2;
uniform float scan_density = 70.0;  // lines per metre (world y)
uniform float flicker = 0.05;
uniform float scan_strength = 0.22;
uniform float dim = 1.0;            // dead / static figures fade to this
uniform float smooth_normals = 0.0; // 0 = flat facets from screen derivatives, 1 = the mesh's normals
uniform float key_light = 0.0;      // 0..1: light the fill from above the viewer's shoulder
// A textured model keeps its surface on the glass: panel seams from its normal map, light and
// dark plates from its base colour, its lit lenses and strips from its emission map.
uniform float detail = 0.0;
uniform sampler2D detail_albedo : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_glow : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;
uniform bool has_normal_map = false;
// An untextured model's surfaces keep their light and dark parts: the surface's own base-colour
// luminance (eyes, visors, trim), or -1 for none.
uniform float surface_lum = -1.0;
uniform float surface_glow = 0.0;   // 1: the surface is an eye or a lamp

void fragment() {
	// faceted normal from screen derivatives: every face of a low-poly mesh reads on its own
	vec3 facet_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(facet_n, VIEW) < 0.0) facet_n = -facet_n;
	vec3 mesh_n = normalize(NORMAL);
	if (has_normal_map && detail > 0.0) {
		// imported normal maps may keep only x and y: rebuild z
		vec2 t = texture(detail_normal, UV).xy * 2.0 - 1.0;
		float tz = sqrt(max(1.0 - dot(t, t), 0.0));
		mesh_n = normalize(mix(mesh_n, normalize(TANGENT * t.x + BINORMAL * t.y + mesh_n * tz), detail));
	}
	if (dot(mesh_n, VIEW) < 0.0) mesh_n = -mesh_n;
	vec3 n = normalize(mix(facet_n, mesh_n, smooth_normals));
	float facing = min(abs(dot(n, VIEW)), 1.0);  // pow() of a negative base is NaN
	float fres = pow(1.0 - facing, fresnel_power);
	float facet = 0.55 + 0.45 * facing; // flat-shade the fill a little so planes separate
	float key = max(dot(n, normalize(vec3(-0.35, 0.8, 0.5))), 0.0);
	float fill = mix(facet, 0.06 + 1.5 * key * key, key_light);
	vec3 glow = vec3(0.0);
	if (surface_lum >= 0.0) fill *= 0.25 + 1.6 * smoothstep(0.0, 0.4, surface_lum);
	if (detail > 0.0) {
		float lum = dot(texture(detail_albedo, UV).rgb, vec3(0.3, 0.59, 0.11));
		fill *= mix(1.0, 0.18 + 2.0 * smoothstep(0.04, 0.7, lum), detail);
		glow = texture(detail_glow, UV).rgb * detail;
	}
	float scan = smoothstep(0.55, 1.0, sin(world_pos.y * scan_density * 6.2832 - TIME * 2.4) * 0.5 + 0.5);
	float sweep = smoothstep(0.08, 0.0, abs(fract(world_pos.y * 0.6 - TIME * 0.35) - 0.5) - 0.42);
	float flick = 1.0 - flicker * step(0.82, hash(floor(TIME * 30.0)));
	float h = reveal_height();
	float cut = reveal_cut();
	if (h > cut) discard;
	float line = smoothstep(0.05, 0.0, cut - h) * step(reveal, 0.999);
	float drop = 1.0;
	if (glitch > 0.001) {
		float band = floor(world_pos.y * 40.0 + floor(TIME * 20.0));
		drop = 1.0 - glitch * 0.8 * step(0.7, hash(band));
	}
	vec3 col = tint.rgb * (body * fill + fres * 1.35 + scan * scan_strength + sweep * 0.35);
	col += edge_tint.rgb * (pow(fres, 3.0) * 0.6 + line * 2.4);
	col += mix(tint.rgb, edge_tint.rgb, 0.5) * dot(glow, vec3(0.333)) * 2.2;
	col += mix(tint.rgb, edge_tint.rgb, 0.7) * surface_glow * 1.6;
	// a glitching projection also flashes white on whole frames
	col += edge_tint.rgb * glitch * 0.5 * step(0.6, hash(floor(TIME * 18.0) + 7.0));
	ALBEDO = col * intensity * flick * drop * dim;
}
