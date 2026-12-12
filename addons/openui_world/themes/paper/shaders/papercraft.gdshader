// Papercraft: a stock low-poly model rebuilt as a folded card model. Every face is flat (normals
// from screen derivatives, so each fold reads), the model's own texture is printed in a few flat
// tones of coloured card with ink where its colours meet (eyes, mouth, trim), a faint paper grain,
// light falls in three crisp bands like a desk lamp on card, and the ink outline is a separate pass (ink_outline.gdshader as next_pass). Same uniform contract as the
// dungeon's figure.gdshader (source_texture, source_tint, tint, flash, fade), so a part that
// repaints its figure for a theme can use it as-is. Forward+ and Compatibility.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D source_texture : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 source_tint : source_color = vec4(1.0);
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 flash = vec4(1.0, 0.7, 0.4, 0.0);
uniform float fade : hint_range(0.0, 1.0) = 1.0;
// card stock: the model's colour printed richer, like coloured card
uniform vec3 paper_color : source_color = vec3(0.949, 0.910, 0.835);
uniform float stock = 0.0;
uniform float saturation = 1.35;
// the model's texture is printed in a few flat tones, not a smooth gradient
uniform float tones = 4.0;
uniform float contrast = 1.35;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float grain_scale = 9.0;
uniform float grain_strength = 0.06;
// a lamp, a flame: the face keeps a little of its own light
uniform vec3 glow : source_color = vec3(0.0);
// soft fill so the shadow side of a fold stays a coloured card, never black
uniform float fill = 0.26;
// printed ink: where the texture changes colour (an eye socket, a mouth, a beard line) and
// where it is darkest, the face is lettered in ink, so a skull is never a blank white ball
uniform vec3 ink : source_color = vec3(0.106, 0.102, 0.09);
uniform float ink_edge = 0.9;
uniform float ink_dark = 0.3;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 facet = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(facet, VIEW) < 0.0) facet = -facet;
	NORMAL = facet;
	vec3 src = (texture(source_texture, UV) * source_tint).rgb;
	float lum = dot(src, vec3(0.299, 0.587, 0.114));
	// posterize the brightness, keep the hue: flat printed tones
	// (a contrast curve deepens the darker tones: eye sockets, mouths, the shade of a hood)
	float stepped = pow((floor(lum * tones) + 0.65) / tones, contrast);
	vec3 card = src * clamp(stepped / max(lum, 0.02), 0.0, 1.6);
	card = mix(vec3(dot(card, vec3(0.299, 0.587, 0.114))), card, saturation);
	card = clamp(mix(card, paper_color, stock), 0.0, 1.0);
	// ink where the texture's colour changes across a pixel, and in its darkest swatches
	float edge = smoothstep(0.06, 0.2, fwidth(lum) * ink_edge);
	float dark = (1.0 - smoothstep(ink_dark * 0.6, ink_dark, lum)) * step(0.001, ink_dark);
	card = mix(card, ink, max(edge, dark) * 0.85);
	// triplanar-ish grain in world space: card fibres do not stretch with the model's UVs
	vec2 g_uv = abs(facet.y) > 0.6 ? world_pos.xz : (abs(facet.x) > abs(facet.z) ? world_pos.zy : world_pos.xy);
	float fibre = texture(grain, g_uv * grain_scale).r;
	card *= 1.0 - grain_strength + grain_strength * 2.0 * fibre;
	ALBEDO = card * tint.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	float facing = clamp(dot(facet, VIEW), 0.0, 1.0);
	EMISSION = ALBEDO * fill * (0.35 + 0.65 * facing) * 0.5 + glow;
	EMISSION += flash.rgb * flash.a * (0.4 + 2.0 * pow(1.0 - facing, 2.0));
	if (fade < 0.999) {
		float n = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
		if (n > fade) discard;
	}
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// three printed bands: shade, half tone and lit card, with crisp steps between them
	float lit = 0.18 + smoothstep(-0.02, 0.04, ndl) * 0.42 + smoothstep(0.42, 0.48, ndl) * 0.5;
	DIFFUSE_LIGHT += lit * ATTENUATION * LIGHT_COLOR / PI;
}
