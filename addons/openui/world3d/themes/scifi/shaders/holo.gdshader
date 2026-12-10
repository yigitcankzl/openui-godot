shader_type spatial;
// Projected hologram for solid low-poly figures: faceted fresnel shell, world-space scanlines,
// a slow bright sweep, frame flicker, a bottom-to-top materialize line and a glitch that
// slices the mesh sideways. Additive, unshaded; works in Forward+ and Compatibility.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, specular_disabled;

uniform vec4 tint : source_color = vec4(0.247, 0.878, 0.91, 1.0);
uniform vec4 edge_tint : source_color = vec4(0.86, 0.97, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float body = 0.16;          // how much the faces fill in, not just the rim
uniform float fresnel_power = 2.2;
uniform float scan_density = 70.0;  // lines per metre (world y)
uniform float flicker = 0.05;
uniform float reveal = 1.0;         // 0 = nothing, 1 = fully projected
uniform float reveal_bottom = 0.0;  // object-space y range the reveal climbs through
uniform float reveal_top = 1.0;
uniform float glitch = 0.0;         // 0..1: slices, jitter, dropout
uniform float dim = 1.0;            // dead / static figures fade to this

varying vec3 obj_pos;
varying vec3 world_pos;

float hash(float n) { return fract(sin(n) * 43758.5453123); }

void vertex() {
	obj_pos = VERTEX;
	if (glitch > 0.001) {
		float frame = floor(TIME * 24.0);
		float band = floor(VERTEX.y * 14.0 + frame * 0.37);
		float pick = step(0.45, hash(band * 1.7 + frame));
		VERTEX.x += (hash(band + frame * 3.1) - 0.5) * 0.5 * glitch * pick;
		VERTEX.z += (hash(band * 2.3 + frame) - 0.5) * 0.05 * glitch * pick;
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// faceted normal from screen derivatives: every face of the low-poly mesh reads on its own
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	float facing = abs(dot(n, VIEW));
	float fres = pow(1.0 - facing, fresnel_power);
	float facet = 0.55 + 0.45 * facing; // flat-shade the fill a little so planes separate
	float scan = smoothstep(0.55, 1.0, sin(world_pos.y * scan_density * 6.2832 - TIME * 2.4) * 0.5 + 0.5);
	float sweep = smoothstep(0.08, 0.0, abs(fract(world_pos.y * 0.6 - TIME * 0.35) - 0.5) - 0.42);
	float flick = 1.0 - flicker * step(0.82, hash(floor(TIME * 30.0)));
	float h = (obj_pos.y - reveal_bottom) / max(reveal_top - reveal_bottom, 0.001);
	float cut = reveal * 1.08 - 0.04;
	if (h > cut) discard;
	float line = smoothstep(0.05, 0.0, cut - h) * step(reveal, 0.999);
	float drop = 1.0;
	if (glitch > 0.001) {
		float band = floor(world_pos.y * 40.0 + floor(TIME * 20.0));
		drop = 1.0 - glitch * 0.8 * step(0.7, hash(band));
	}
	vec3 col = tint.rgb * (body * facet + fres * 1.35 + scan * 0.22 + sweep * 0.35);
	col += edge_tint.rgb * (pow(fres, 3.0) * 0.6 + line * 2.4);
	// a glitching projection also flashes white on whole frames
	col += edge_tint.rgb * glitch * 0.5 * step(0.6, hash(floor(TIME * 18.0) + 7.0));
	ALBEDO = col * intensity * flick * drop * dim;
}
