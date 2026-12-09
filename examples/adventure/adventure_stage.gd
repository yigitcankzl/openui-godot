class_name AdventureStage
extends RefCounted

## The table the world is played on. Its wood, play mat, trim and practical lights are tinted
## from the active OpenUIWorldTheme (palette keys "table", "mat", "mat_line", "trim"), so a
## theme switch re-dresses the table together with the parts standing on it.

const MAT_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec3 base_color : source_color = vec3(0.16, 0.10, 0.07);
uniform vec3 line_color : source_color = vec3(0.55, 0.36, 0.18);
uniform vec3 border_color : source_color = vec3(0.85, 0.55, 0.25);
uniform vec2 half_size = vec2(1.54, 0.65);
uniform float grid = 0.16;
uniform float grid_strength = 0.55;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec3 local_pos;
void vertex() { local_pos = VERTEX; }
void fragment() {
	vec2 p = local_pos.xz;
	float coarse = texture(grain, p * 0.35).r;
	float fine = texture(grain, p * 2.6 + vec2(0.37, 0.11)).r;
	vec3 c = base_color * (0.78 + 0.34 * coarse) * (0.9 + 0.16 * fine);
	vec2 edge = half_size - abs(p);
	float d = min(edge.x, edge.y);
	// Battle-mat grid that fades out before the tooled border.
	vec2 g = abs(fract(p / grid) - 0.5) * grid;
	float line = 1.0 - smoothstep(0.0025, 0.0055, min(0.5 * grid - g.x, 0.5 * grid - g.y));
	float inside = smoothstep(0.09, 0.16, d);
	c = mix(c, line_color, line * grid_strength * inside);
	// Tooled double border.
	float b1 = 1.0 - smoothstep(0.003, 0.006, abs(d - 0.055));
	float b2 = 1.0 - smoothstep(0.0015, 0.0035, abs(d - 0.075));
	c = mix(c, border_color, clamp(b1 * 0.85 + b2 * 0.55, 0.0, 1.0));
	// Worn, darker rim where hands rest.
	c *= mix(0.62, 1.0, smoothstep(0.0, 0.22, d));
	ALBEDO = c;
	ROUGHNESS = 0.78 - 0.18 * fine;
	SPECULAR = 0.35;
}
"""

var wood: StandardMaterial3D
var dark_wood: StandardMaterial3D
var mat: ShaderMaterial
var trim: StandardMaterial3D
var practicals: Array[Light3D] = []


var _fade: Tween
var _root: Node3D

func build(root: Node3D, table_height: float, table_z: float) -> void:
	_root = root
	var preview := preload("res://examples/parts_preview/preview_stage.gd")
	wood = preview.pbr("oak_wood_planks", "oak_wood_planks", Vector3(1.3, 1.3, 1.3), Color("6a5d52"), 0.72)
	dark_wood = preview.pbr("oak_wood_planks", "oak_wood_planks", Vector3(1.1, 1.1, 1.1), Color("3e342d"), 0.85)
	# A thick bevelled rail around a sunken play mat reads as a real game table, not a slab.
	preview.box(root, Vector3(0, table_height - 0.06, table_z), Vector3(3.3, 0.1, 1.5), dark_wood)
	for side in [-1.0, 1.0]:
		preview.box(root, Vector3(0, table_height + 0.025, table_z + side * 0.705), Vector3(3.3, 0.05, 0.09), wood)
		preview.box(root, Vector3(side * 1.605, table_height + 0.025, table_z), Vector3(0.09, 0.05, 1.32), wood)
	preview.box(root, Vector3(0, table_height - 0.13, table_z), Vector3(3.1, 0.07, 1.3), dark_wood)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			preview.box(root, Vector3(sx * 1.45, (table_height - 0.1) * 0.5, table_z + sz * 0.6), Vector3(0.14, table_height - 0.1, 0.14), dark_wood)
	var shader := Shader.new()
	shader.code = MAT_SHADER
	mat = ShaderMaterial.new()
	mat.shader = shader
	var noise := FastNoiseLite.new()
	noise.frequency = 0.9
	noise.fractal_octaves = 5
	var grain := NoiseTexture2D.new()
	grain.width = 512
	grain.height = 512
	grain.seamless = true
	grain.noise = noise
	mat.set_shader_parameter("grain", grain)
	mat.set_shader_parameter("half_size", Vector2(1.56, 0.66))
	var surface := preview.box(root, Vector3(0, table_height + 0.014, table_z), Vector3(3.12, 0.012, 1.32), mat)
	surface.name = "PlayMat"
	trim = StandardMaterial3D.new()
	trim.metallic = 0.75
	trim.roughness = 0.38
	for side in [-1.0, 1.0]:
		preview.box(root, Vector3(0, table_height + 0.052, table_z + side * 0.705), Vector3(3.3, 0.004, 0.012), trim)
		preview.box(root, Vector3(side * 1.605, table_height + 0.052, table_z), Vector3(0.012, 0.004, 1.42), trim)


## Restyles the table from the theme palette; with fade > 0 the colours cross-fade.
func apply_theme(theme: OpenUIWorldTheme, fade := 0.0) -> void:
	if theme == null or mat == null: return
	var from := _colors()
	var to := [
		theme.color("table", Color("6a5d52")),
		theme.color("table", Color("6a5d52")).darkened(0.42),
		theme.color("mat", Color("2a1c14")),
		theme.color("mat_line", theme.color("muted")),
		theme.color("trim", theme.color("accent")),
		theme.key_light_color,
	]
	if _fade != null and _fade.is_valid(): _fade.kill()
	if fade <= 0.0 or from.is_empty() or _root == null or not _root.is_inside_tree():
		_set_colors(to)
		return
	_fade = _root.create_tween()
	_fade.tween_method(func(t: float) -> void:
		var mixed := []
		for i in to.size(): mixed.append((from[i] as Color).lerp(to[i], t))
		_set_colors(mixed), 0.0, 1.0, fade).set_trans(Tween.TRANS_SINE)


func _colors() -> Array:
	if mat.get_shader_parameter("base_color") == null: return []
	var light_color := Color.WHITE
	for light in practicals:
		if is_instance_valid(light): light_color = light.light_color
	return [wood.albedo_color, dark_wood.albedo_color, mat.get_shader_parameter("base_color"),
		mat.get_shader_parameter("line_color"), mat.get_shader_parameter("border_color"), light_color]


func _set_colors(c: Array) -> void:
	wood.albedo_color = c[0]
	dark_wood.albedo_color = c[1]
	mat.set_shader_parameter("base_color", c[2])
	mat.set_shader_parameter("line_color", c[3])
	mat.set_shader_parameter("border_color", c[4])
	trim.albedo_color = c[4]
	for light in practicals:
		if is_instance_valid(light): light.light_color = c[5]
