// Painted-miniature look for stock character models: the source texture is read as a
// value map and repainted in two theme tones (bone over a dark wash), with a hint of the
// original paint, three-band light and a cool rim. Used through part_styles.Enemy.figure_shader.
// Uniform contract (set by the part): source_texture, source_tint, tint, flash, fade.
shader_type spatial;
render_mode cull_back;

uniform sampler2D source_texture : source_color, filter_linear_mipmap;
uniform vec4 source_tint : source_color = vec4(1.0);
uniform vec4 figure_light : source_color = vec4(0.85, 0.80, 0.69, 1.0);
uniform vec4 figure_dark : source_color = vec4(0.16, 0.11, 0.08, 1.0);
uniform float paint : hint_range(0.0, 1.0) = 0.22;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 flash = vec4(1.0, 0.7, 0.4, 0.0);
uniform float fade : hint_range(0.0, 1.0) = 1.0;
// A painter's fill from the viewer's side and a warm candle rim on the right, independent of
// the scene's lights, so faces under hats and hoods still read on a dark table.
uniform vec4 fill_color : source_color = vec4(0.78, 0.8, 0.9, 1.0);
uniform float fill = 0.55;
uniform vec4 rim_color : source_color = vec4(1.0, 0.68, 0.38, 1.0);
uniform float rim_strength = 0.55;

void fragment() {
	vec4 src = texture(source_texture, UV) * source_tint;
	float value = dot(src.rgb, vec3(0.299, 0.587, 0.114));
	float shaped = smoothstep(0.06, 0.78, value);
	vec3 resin = mix(figure_dark.rgb, figure_light.rgb, shaped);
	vec3 painted = mix(resin, src.rgb * figure_light.rgb * 1.25, paint);
	ALBEDO = painted * tint.rgb;
	ROUGHNESS = mix(0.82, 0.55, shaped);
	SPECULAR = 0.3;
	// Focus and hit flashes live on the silhouette edge, so a dark figure is outlined, not repainted.
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 2.0);
	EMISSION = flash.rgb * flash.a * (0.25 + 3.0 * fresnel);
	// fill: strongest on surfaces turned to the viewer (faces), lifted by the figure's value so
	// the bone reads and the dark wash stays dark
	EMISSION += ALBEDO * fill_color.rgb * fill * (0.25 + 0.75 * facing) * (0.35 + 0.65 * shaped);
	float side = smoothstep(-0.1, 0.7, NORMAL.x);
	EMISSION += rim_color.rgb * rim_strength * pow(1.0 - facing, 3.0) * side * fade;
	// Dithered fade keeps the figure opaque (and shadow-casting) while it dissolves.
	if (fade < 0.999) {
		float n = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
		if (n > fade) discard;
	}
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float bands = smoothstep(-0.08, 0.04, ndl) * 0.5 + smoothstep(0.38, 0.5, ndl) * 0.5;
	DIFFUSE_LIGHT += bands * ATTENUATION * LIGHT_COLOR / PI;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * clamp(dot(LIGHT, -VIEW), 0.0, 1.0);
	DIFFUSE_LIGHT += rim * ATTENUATION * LIGHT_COLOR * 0.6;
}
