shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

// The rift inside the portal arch: a slow violet swirl, brightest at the rim of the opening.
uniform vec4 core : source_color = vec4(0.42, 0.22, 0.95, 1.0);
uniform vec4 edge : source_color = vec4(0.9, 0.65, 1.0, 1.0);
uniform float energy = 1.6;

void fragment() {
	vec2 p = (UV - vec2(0.5, 0.55)) * vec2(1.0, 1.35);
	float r = length(p);
	float a = atan(p.y, p.x);
	float swirl = sin(a * 5.0 + r * 18.0 - TIME * 1.6) * 0.5 + 0.5;
	float mask = 1.0 - smoothstep(0.38, 0.5, r);
	float rim = smoothstep(0.2, 0.46, r) * mask;
	vec3 color = mix(core.rgb * (0.45 + swirl * 0.55), edge.rgb, rim * 0.8);
	ALBEDO = color * energy * mask;
	ALPHA = mask;
}
