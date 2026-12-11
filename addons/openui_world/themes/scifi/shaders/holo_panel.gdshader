shader_type spatial;
// Flat holographic readout: dark glass with a chamfered outline, corner ticks, an optional
// header band, fine scanlines and a print-in wipe. Sizes are in metres (world_size) so a
// 1 mm rule stays 1 mm on every panel. Mixed (not additive) so lettering on top stays legible.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;

uniform vec2 world_size = vec2(0.6, 0.4);
uniform vec4 fill : source_color = vec4(0.027, 0.055, 0.106, 0.78);
uniform vec4 line : source_color = vec4(0.247, 0.878, 0.91, 1.0);
uniform vec4 tick : source_color = vec4(0.918, 0.965, 1.0, 1.0);
uniform float border = 0.0035;
uniform float chamfer = 0.04;       // top-left and bottom-right cut, metres
uniform float tick_length = 0.05;
uniform float header = 0.0;         // header band height, metres (0 = none)
uniform float header_alpha = 0.32;
uniform float glow = 1.0;           // HDR boost for the rule so it catches the bloom
uniform float reveal = 1.0;         // 0..1 top-to-bottom print-in
uniform float glitch = 0.0;
uniform float fade = 1.0;
uniform float texture_mix = 0.0;    // 1 = draw `art` (white glyph) inside, tinted line colour
uniform sampler2D art : source_color, filter_linear_mipmap, hint_default_transparent;
uniform vec4 art_rect = vec4(0.0, 0.0, 1.0, 1.0); // uv rect where the glyph sits

float hash(float n) { return fract(sin(n) * 43758.5453123); }

void fragment() {
	vec2 uv = UV;
	if (glitch > 0.001) {
		float band = floor(uv.y * 22.0 + floor(TIME * 22.0));
		uv.x += (hash(band) - 0.5) * 0.08 * glitch * step(0.6, hash(band * 1.3));
	}
	vec2 h = world_size * 0.5;
	vec2 p = (uv - 0.5) * world_size;
	p.y = -p.y;
	vec2 q = abs(p) - h;
	float d = max(q.x, q.y);
	float d_tl = ((-p.x) + p.y - (h.x + h.y - chamfer)) * 0.70710678;
	float d_br = (p.x - p.y - (h.x + h.y - chamfer)) * 0.70710678;
	d = max(d, max(d_tl, d_br));
	float aa = max(fwidth(d), 0.0004);
	if (d > aa) discard;
	float inside = 1.0 - smoothstep(-aa, aa, d);
	float rule = smoothstep(-border - aa, -border + aa, d);
	// bright ticks on the two square corners (top-right, bottom-left)
	vec2 tr = vec2(h.x, h.y) - p;
	vec2 bl = p + vec2(h.x, h.y);
	float near_tr = step(min(tr.x, tr.y), border * 2.2) * step(max(tr.x, tr.y), tick_length);
	float near_bl = step(min(bl.x, bl.y), border * 2.2) * step(max(bl.x, bl.y), tick_length);
	float ticks = clamp(near_tr + near_bl, 0.0, 1.0);
	float scan = 0.5 + 0.5 * sin(p.y * 900.0);
	float sweep = smoothstep(0.012, 0.0, abs(fract(-p.y / world_size.y * 0.5 - TIME * 0.12) - 0.5));
	vec3 col = fill.rgb * (0.86 + 0.14 * scan) + line.rgb * sweep * 0.05;
	float a = fill.a;
	if (header > 0.0 && p.y > h.y - header) {
		col = mix(col, line.rgb * 0.55, header_alpha);
		a = max(a, 0.86);
	}
	if (texture_mix > 0.0) {
		vec2 auv = (UV - art_rect.xy) / art_rect.zw;
		if (auv.x >= 0.0 && auv.y >= 0.0 && auv.x <= 1.0 && auv.y <= 1.0) {
			vec4 g = texture(art, auv);
			col = mix(col, line.rgb * glow * 1.3, g.a * texture_mix);
			a = max(a, g.a * texture_mix);
		}
	}
	col = mix(col, line.rgb * glow, rule);
	col = mix(col, tick.rgb * glow * 1.4, ticks);
	a = max(a, max(rule, ticks));
	// print-in: rows appear top to bottom behind a hot scan line
	float row = 1.0 - uv.y;
	float cut = 1.0 - reveal * 1.06;
	if (row < cut) discard;
	float hot = smoothstep(0.035, 0.0, row - cut) * step(reveal, 0.999);
	col += tick.rgb * hot * 2.0;
	a = max(a, hot);
	ALBEDO = col;
	ALPHA = a * inside * fade;
}
