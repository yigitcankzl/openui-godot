shader_type spatial;
// A projected river channel lying on the holo-table glass: two lit banks, a translucent fill,
// flow chevrons running along it and both ends fading out. Additive, unshaded; works in
// Forward+ and Compatibility. reveal / glitch / intensity / dim match holo.gdshader so the skin's
// projection tweens drive it the same way (reveal draws the channel in along its length).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;

uniform vec4 tint : source_color = vec4(0.247, 0.878, 0.91, 1.0);
uniform vec4 edge_tint : source_color = vec4(0.86, 0.97, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float flow = 0.18;        // chevron speed, in channel lengths per second
uniform float reveal = 1.0;
uniform float glitch = 0.0;
uniform float dim = 1.0;
uniform float channel_length = 5.6; // plane size along UV.x, in the plane's units (chevron spacing)

float hash(float n) { return fract(sin(n) * 43758.5453123); }

void fragment() {
	vec2 uv = UV;
	if (glitch > 0.001) {
		float band = floor(uv.x * 30.0 + floor(TIME * 20.0));
		uv.y += (hash(band) - 0.5) * 0.3 * glitch * step(0.6, hash(band * 1.3));
	}
	if (uv.x > reveal * 1.04) discard;
	float across = abs(uv.y - 0.5) * 2.0;
	float bank = smoothstep(0.78, 0.9, across) * (1.0 - smoothstep(0.95, 1.0, across));
	float fill = 1.0 - smoothstep(0.6, 0.95, across);
	// chevrons pointing downstream (+UV.x), spaced about one width apart
	float along = (uv.x - TIME * flow) * channel_length / 0.7;
	float chevron = fract(along - abs(uv.y - 0.5) * 0.9);
	float marks = smoothstep(0.0, 0.08, chevron) * (1.0 - smoothstep(0.16, 0.26, chevron)) * (1.0 - smoothstep(0.45, 0.7, across));
	// fine current lines along the channel
	float lines = smoothstep(0.75, 1.0, sin(uv.y * 60.0 + sin(uv.x * 40.0 - TIME * 1.5) * 0.6) * 0.5 + 0.5) * fill;
	float ends = smoothstep(0.0, 0.1, UV.x) * smoothstep(1.0, 0.88, UV.x);
	float front = smoothstep(0.04, 0.0, abs(uv.x - reveal)) * step(reveal, 0.999);
	vec3 col = tint.rgb * (fill * 0.18 + lines * 0.12 + marks * 0.55) + edge_tint.rgb * (bank * 0.9 + front * 1.5);
	float flick = 1.0 - 0.05 * step(0.85, hash(floor(TIME * 30.0)));
	ALBEDO = col * ends * intensity * dim * flick;
}
