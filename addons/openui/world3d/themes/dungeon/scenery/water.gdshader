shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

// A painted stream for the miniature table: dark middle, lighter banks, slow ripples, and both
// ends fading out so the river seems to run on beyond the table.
uniform vec4 deep : source_color = vec4(0.09, 0.18, 0.22, 1.0);
uniform vec4 shallow : source_color = vec4(0.25, 0.42, 0.44, 1.0);
uniform vec4 foam : source_color = vec4(0.72, 0.8, 0.78, 1.0);
uniform float flow = 0.06;

float wave(vec2 p) {
	return sin(p.x * 23.0 + sin(p.y * 9.0) * 2.0) * 0.5 + 0.5;
}

void fragment() {
	vec2 uv = UV;
	float across = abs(uv.y - 0.5) * 2.0;
	float t = TIME * flow;
	float ripple = wave(vec2(uv.x * 3.0 - t * 4.0, uv.y * 2.0 + t)) * wave(vec2(uv.x * 5.0 + t * 2.0, uv.y * 3.0 - t * 0.7));
	vec3 color = mix(deep.rgb, shallow.rgb, smoothstep(0.25, 0.95, across));
	color = mix(color, foam.rgb, smoothstep(0.82, 0.98, ripple) * 0.35 + smoothstep(0.88, 1.0, across) * 0.25);
	ALBEDO = color;
	ROUGHNESS = 0.18;
	SPECULAR = 0.6;
	float ends = smoothstep(0.0, 0.16, uv.x) * smoothstep(1.0, 0.84, uv.x);
	float banks = 1.0 - smoothstep(0.92, 1.0, across);
	ALPHA = ends * banks * 0.95;
}
