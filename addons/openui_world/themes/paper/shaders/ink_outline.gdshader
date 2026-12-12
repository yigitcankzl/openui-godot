// Ink outline for papercraft models: an inverted hull pushed out in screen space, so the line is
// the same width in pixels near and far (about `width` pixels at 720p, scaled with the viewport).
// Used as the next_pass of papercraft.gdshader. Forward+ and Compatibility.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, specular_disabled;

uniform vec4 ink : source_color = vec4(0.106, 0.102, 0.09, 1.0);
uniform float width = 2.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 n = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 dir = (PROJECTION_MATRIX * vec4(n, 0.0)).xy;
	float len = length(dir);
	if (len > 0.0001) {
		vec2 px = dir / len * width * (VIEWPORT_SIZE.y / 720.0);
		clip.xy += px * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	ALBEDO = ink.rgb;
	if (fade < 0.999) {
		float n = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
		if (n > fade) discard;
	}
}
