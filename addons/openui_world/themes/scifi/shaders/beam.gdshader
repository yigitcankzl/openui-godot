shader_type spatial;
// Projector light cone from an emitter disc to the hologram above it: brightest at the
// lens, thinning with height, soft at the silhouette, with faint rising stripes.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, specular_disabled;

uniform vec4 tint : source_color = vec4(0.247, 0.878, 0.91, 1.0);
uniform float strength = 0.35;
uniform float height = 1.0;   // object-space height of the cone, centred on 0

varying float rise;

void vertex() {
	rise = clamp(VERTEX.y / height + 0.5, 0.0, 1.0);
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), VIEW));
	float body = pow(facing, 1.6);
	float fall = pow(1.0 - rise, 1.8);
	float stripes = 0.75 + 0.25 * sin(rise * 40.0 - TIME * 3.0);
	ALBEDO = tint.rgb * strength * body * fall * stripes;
}
