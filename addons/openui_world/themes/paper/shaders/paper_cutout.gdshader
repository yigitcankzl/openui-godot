// Paper cutout: art luminance decides paper vs ink, alpha is the die-cut line.
// colour_art: the art is a printed colour illustration (figures rendered from models); it is
// printed as is on the theme's paper, white margins taking the paper tone.
// Front faces show the printed art, back faces plain card; `edge` turns a quad into
// the darker cut edge that peeks out behind the front sheet.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley;

uniform sampler2D art : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 paper_color : source_color = vec3(0.949, 0.910, 0.835);
uniform vec3 back_color : source_color = vec3(0.847, 0.796, 0.690);
uniform vec3 ink_color : source_color = vec3(0.106, 0.102, 0.090);
uniform vec3 accent_color : source_color = vec3(0.851, 0.220, 0.118);
uniform float accent = 0.0;
uniform float colour_art = 0.0;
uniform float edge = 0.0;
uniform float glow = 0.0;
uniform vec2 world_size = vec2(1.0, 1.0);
uniform float grain_scale = 2.2;
// Tear: 0 = whole sheet, -1 = keep left of a jagged seam, 1 = keep right.
uniform float tear_side = 0.0;
uniform float tear_seed = 0.0;
uniform vec4 uv_rect = vec4(0.0, 0.0, 1.0, 1.0);
// Open-book pages: each half of a PlaneMesh bows up, dipping into the gutter.
uniform float page_curl = 0.0;
uniform float page_width = 1.0;

void vertex() {
	if (page_curl > 0.0) {
		float u = fract(UV.x * 2.0);
		float h = page_curl * pow(sin(3.14159 * u), 0.35);
		VERTEX.y += h;
		float slope = page_curl * 0.35 * 3.14159 * cos(3.14159 * u) * pow(max(sin(3.14159 * u), 0.02), -0.65) / (page_width * 0.5);
		NORMAL = normalize(vec3(-slope, 1.0, 0.0));
	}
}

float seam(float y) {
	return 0.5 + 0.035 * sin(y * 37.0 + tear_seed) + 0.025 * sin(y * 91.0 + tear_seed * 2.3) + 0.04 * (fract(sin(floor(y * 18.0) * 12.9898 + tear_seed) * 43758.5) - 0.5);
}

void fragment() {
	vec2 uv = uv_rect.xy + UV * uv_rect.zw;
	vec4 a = texture(art, uv);
	vec2 guv = UV * world_size * grain_scale;
	float g = texture(grain, guv).r;
	float paper_amount = a.r;
	vec3 ink = mix(ink_color, accent_color, accent);
	vec3 col;
	if (colour_art > 0.5) paper_amount = dot(a.rgb, vec3(0.299, 0.587, 0.114));
	if (edge > 0.5) {
		col = back_color * 0.72;
	} else if (FRONT_FACING && colour_art > 0.5) {
		vec3 c = a.rgb;
		vec3 printed = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)) * paper_color;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		// the web build tonemaps linearly (PaperStage._compat_grade), which leaves mid inks
		// muddy next to Forward+'s AgX; lift them so the print reads the same
		printed = pow(printed, vec3(0.5));
#endif
		// focus turns the pen lines vermilion, as it does on the ink drawings
		float line = 1.0 - smoothstep(0.08, 0.22, paper_amount);
		col = mix(printed, ink, line * accent);
	} else if (FRONT_FACING) {
		col = mix(ink, paper_color, paper_amount);
	} else {
		col = back_color;
	}
	// paper fibre: only the paper takes the grain, ink sits on top
	col *= mix(1.0, 0.86 + 0.2 * g, mix(0.35, 1.0, paper_amount));
	col = mix(col, accent_color, glow * 0.22 * (1.0 - paper_amount));
	ALBEDO = col;
	ROUGHNESS = mix(0.55, 0.93, paper_amount);
	SPECULAR = 0.18;
	NORMAL_MAP = texture(grain_normal, guv).rgb;
	NORMAL_MAP_DEPTH = 0.55;
	float alpha = a.a;
	if (tear_side != 0.0) {
		float s = seam(uv.y);
		alpha *= tear_side < 0.0 ? step(uv.x, s) : step(s, uv.x);
	}
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
