shader_type spatial;
// The projection surface of the holo-table and the deck floor: dark glass, a metric grid
// (fine every 10 cm, strong every 50 cm), range rings, a slow radar sweep and an elliptical
// falloff toward the rim. Coordinates are object-space metres so the grid never swims.
render_mode unshaded, cull_back, shadows_disabled, specular_disabled;

uniform vec4 base : source_color = vec4(0.02, 0.035, 0.07, 1.0);
uniform vec4 line : source_color = vec4(0.247, 0.878, 0.91, 1.0);
uniform float minor = 0.1;
uniform float major = 0.5;
uniform float minor_alpha = 0.10;
uniform float major_alpha = 0.26;
uniform vec2 extent = vec2(1.4, 0.9);    // half-size of the lit area (ellipse)
uniform float rings = 1.0;
uniform float sweep = 1.0;
uniform float glow = 1.0;
uniform float edge_glow = 0.0;           // brighter rim near the ellipse edge
uniform float hex = 0.0;                 // > 0: a hex lattice (cell across flats, metres) instead of the square grid
uniform float hex_alpha = 0.16;
uniform float hex_cells = 0.0;           // faint lit data cells that wake and sleep

varying vec3 obj_pos;

void vertex() {
	obj_pos = VERTEX;
}

float grid_line(vec2 p, float step_size, float width) {
	vec2 g = abs(fract(p / step_size - 0.5) - 0.5) * step_size;
	vec2 w = fwidth(p) * width;
	vec2 l = 1.0 - smoothstep(w * 0.5, w * 1.5, g);
	return max(l.x, l.y);
}

// Hex lattice: returns (offset from the cell centre, cell id), in cell units.
const vec2 HEX_S = vec2(1.0, 1.7320508);
vec4 hex_cell(vec2 uv) {
	vec4 c = floor(vec4(uv, uv - vec2(0.5, 1.0)) / HEX_S.xyxy) + 0.5;
	vec4 h = vec4(uv - c.xy * HEX_S, uv - (c.zw + 0.5) * HEX_S);
	return dot(h.xy, h.xy) < dot(h.zw, h.zw) ? vec4(h.xy, c.xy) : vec4(h.zw, c.zw + 0.5);
}

float hex_radius(vec2 q) {
	q = abs(q);
	return max(dot(q, HEX_S * 0.5), q.x);
}

void fragment() {
	vec2 p = obj_pos.xz;
	float r = length(p / extent);
	float falloff = 1.0 - smoothstep(0.55, 1.02, r);
	float g = 0.0;
	if (hex > 0.0) {
		vec2 uv = p.yx / hex;
		vec4 cell = hex_cell(uv);
		float d = 0.5 - hex_radius(cell.xy);
		float w = fwidth(uv.x) * 1.1;
		g = (1.0 - smoothstep(w * 0.5, w * 1.6, d)) * hex_alpha;
		if (hex_cells > 0.0) {
			float seed = fract(sin(dot(cell.zw, vec2(12.9898, 78.233))) * 43758.5453);
			float wake = smoothstep(0.86, 1.0, sin(TIME * (0.25 + seed * 0.5) + seed * 40.0));
			g += step(0.82, seed) * wake * hex_cells * smoothstep(0.0, 0.12, d);
		}
	} else {
		g = grid_line(p, minor, 1.0) * minor_alpha + grid_line(p, major, 1.6) * major_alpha;
	}
	float ring = 0.0;
	if (rings > 0.0) {
		float rr = length(p);
		float rw = fwidth(rr);
		ring = (1.0 - smoothstep(rw, rw * 2.5, abs(fract(rr / 0.35 + 0.5) - 0.5) * 0.35)) * 0.12 * rings;
	}
	float sw = 0.0;
	if (sweep > 0.0) {
		float ang = atan(p.y, p.x);
		float head = mod(TIME * 0.6, 6.2831853);
		float behind = mod(head - ang, 6.2831853);
		sw = exp(-behind * 2.2) * 0.22 * sweep;
	}
	float rim = edge_glow * smoothstep(0.82, 0.99, r) * (1.0 - smoothstep(0.99, 1.04, r));
	vec3 col = base.rgb + line.rgb * glow * ((g + ring) * falloff + sw * falloff + rim);
	ALBEDO = col;
}
