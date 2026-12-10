@tool
extends Node3D

signal activated(event: Dictionary)
signal sfx(name: String)

const FONT_PATH := "res://assets/fonts/im_fell_english/IMFellEnglish-Regular.ttf"
const FONT_SC_PATH := "res://assets/fonts/im_fell_english_sc/IMFellEnglishSC-Regular.ttf"
const MAP_SIZE := Vector2(1.3, 0.9)
const MAP_Y := 0.012
const FIGURINE_OFFSET := Vector3(-0.075, 0.0, 0.035)
const SPAN := Vector2(0.86, 0.54)

const MAP_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec2 map_size = vec2(1.3, 0.9);
uniform float glow = 0.0;
uniform float seed = 0.0;
uniform sampler2D blotch : repeat_enable, filter_linear_mipmap;
uniform sampler2D fine : repeat_enable, filter_linear_mipmap;
uniform vec3 paper : source_color = vec3(0.9, 0.8, 0.58);
uniform vec3 paper_dark : source_color = vec3(0.78, 0.64, 0.4);
uniform vec3 ink : source_color = vec3(0.2, 0.11, 0.06);
uniform vec3 water : source_color = vec3(0.52, 0.66, 0.66);

float hash(vec2 p) { return fract(sin(dot(p + seed, vec2(127.1, 311.7))) * 43758.5453); }

float land_height(vec2 uv) {
	float n = texture(blotch, uv * 1.1 + seed).r;
	float m = texture(blotch, uv * 2.6 + 0.17).r;
	vec2 q = (uv - 0.5) * vec2(1.0, 1.15);
	return n * 0.7 + m * 0.3 + 0.46 - dot(q, q) * 1.7;
}

float tri(vec2 f, float shrink) {
	float w = 0.5 - shrink;
	return step(f.y, 0.78 - shrink * 1.3 - abs(f.x - 0.5) * 1.5) * step(0.26 + shrink, f.y) * step(abs(f.x - 0.5), w);
}

void vertex() {
	float t = abs(VERTEX.x) / (map_size.x * 0.5);
	VERTEX.y += 0.004 * pow(t, 6.0);
}

void fragment() {
	vec2 uv = UV;
	vec2 p = (uv - 0.5) * map_size;
	float d = min(min(uv.x, 1.0 - uv.x) * map_size.x, min(uv.y, 1.0 - uv.y) * map_size.y);
	float h = land_height(uv);
	float m = texture(blotch, uv * 3.3 + 0.4).r;
	float fib = texture(fine, uv * vec2(14.0, 10.0)).r;
	vec3 col = mix(paper_dark, paper, smoothstep(0.2, 0.85, texture(blotch, uv * 1.9 + 2.0).r));
	col *= 0.92 + 0.16 * fib;
	float sea = step(h, 0.5);
	// sea wash and wave lines
	col = mix(col, water, sea * 0.5);
	float ripple = smoothstep(0.012, 0.0, abs(fract(h * 14.0) - 0.5) - 0.44) * sea * step(0.2, h);
	col = mix(col, ink, ripple * 0.18);
	// coast
	float coast = smoothstep(0.011, 0.004, abs(h - 0.5));
	col = mix(col, ink, coast * 0.85);
	float shore = smoothstep(0.5, 0.455, h) * sea;
	col = mix(col, ink, shore * 0.06);
	// river
	float rv = abs(texture(blotch, uv * 1.6 + 5.1).r - 0.5);
	float river = smoothstep(0.009, 0.004, rv) * step(0.53, h) * step(h, 0.9);
	col = mix(col, vec3(0.3, 0.46, 0.55), river * 0.9);
	// mountains
	vec2 cell = floor(uv * vec2(28.0, 20.0));
	vec2 f = fract(uv * vec2(28.0, 20.0));
	f.y = 1.0 - f.y;
	f = f + (vec2(hash(cell), hash(cell + 3.0)) - 0.5) * vec2(0.18, 0.12);
	float has_m = step(hash(cell + 7.0), 0.75) * step(0.62, m) * step(0.56, h);
	float outline = clamp(tri(f, 0.0) - tri(f, 0.07), 0.0, 1.0);
	float shade = tri(f, 0.04) * step(0.5, f.x) * step(0.35, fract(f.y * 7.0 + f.x * 3.0));
	col = mix(col, ink, has_m * max(outline, shade * 0.7) * 0.9);
	// forest dots
	vec2 fcell = floor(uv * vec2(70.0, 48.0));
	vec2 ff = fract(uv * vec2(70.0, 48.0)) - 0.5 - (vec2(hash(fcell + 1.0), hash(fcell + 2.0)) - 0.5) * 0.4;
	float has_f = step(hash(fcell + 9.0), 0.55) * step(m, 0.38) * step(0.54, h) * (1.0 - has_m);
	float dotm = smoothstep(0.26, 0.2, length(ff * vec2(1.0, 1.2)));
	col = mix(col, vec3(0.22, 0.3, 0.14), has_f * dotm * 0.7);
	// folds
	col *= 1.0 - smoothstep(0.003, 0.0, abs(uv.x - 0.5)) * 0.16 - smoothstep(0.004, 0.0, abs(uv.y - 0.5)) * 0.12;
	// frame
	float fr1 = smoothstep(0.0018, 0.0008, abs(d - 0.03));
	float fr2 = smoothstep(0.0012, 0.0006, abs(d - 0.04));
	float tick = step(0.5, fract((p.x + p.y) * 70.0)) * smoothstep(0.0022, 0.0015, abs(d - 0.0345));
	col = mix(col, ink, max(max(fr1, fr2), tick * 0.7) * 0.9);
	// compass rose in the lower-right corner
	vec2 cp = (uv - vec2(0.915, 0.84)) * map_size;
	float cr = length(cp);
	float spike_v = step(abs(cp.x) * 5.5 + max(cp.y, 0.0) * 0.8 + max(-cp.y, 0.0) * 1.8, 0.085);
	float spike_h = step(abs(cp.y) * 5.5 + abs(cp.x) * 1.4, 0.065);
	float diag = step(abs(abs(cp.x) - abs(cp.y)) * 4.0 + cr * 1.2, 0.05);
	float ringc = smoothstep(0.0016, 0.0007, abs(cr - 0.068));
	float rose = max(max(spike_v, spike_h), max(diag * 0.7, ringc));
	col = mix(col, ink, rose * 0.88);
	// aging: dark border outside the frame and corner stains
	float burn = 1.0 - smoothstep(0.0, 0.05, d + (m - 0.5) * 0.03);
	col = mix(col, vec3(0.34, 0.2, 0.09), burn * 0.8);
	float stain = smoothstep(0.62, 0.84, texture(blotch, uv * 0.9 + 0.6).r) * 0.2;
	col = mix(col, paper_dark * 0.65, stain);
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	EMISSION = vec3(1.0, 0.78, 0.4) * glow * 0.2 * col;
}
"""

var _props: Dictionary = {
	"nodes": [],
	"paths": [],
	"current": "",
	"action": "",
}

@export var nodes: Array = []:
	set(value):
		nodes = value
		_editor_reconfigure()
@export var paths: Array = []:
	set(value):
		paths = value
		_editor_reconfigure()
@export var current: String = "":
	set(value):
		current = value
		_editor_reconfigure()
@export var action: Dictionary = {}:
	set(value):
		action = value
		_editor_reconfigure()

var _built := false
var _focused := false
var _structure_key := ""
var _hovered_node := ""
var _current_node := ""

var _map_root := Node3D.new()
var _map_mesh := MeshInstance3D.new()
var _path_root := Node3D.new()
var _node_root := Node3D.new()
var _figurine := Node3D.new()
var _hit := Area3D.new()
var _map_material := ShaderMaterial.new()
var _font: Font
var _font_sc: Font

var _node_points: Dictionary = {}
var _node_markers: Dictionary = {}
var _pawn_mat := StandardMaterial3D.new()
var _syncing_exports := false
var world_theme: OpenUIWorldTheme


func _ready() -> void:
	_ensure_built()
	set_process_unhandled_input(true)


func set_world_theme(next: OpenUIWorldTheme) -> void:
	world_theme = next
	if not _built: return
	_apply_paper_colors()
	for label in _node_root.find_children("*", "Label3D", true, false): _style_place_label(label as Label3D)


## Paper, ink and water tones come from part_styles.MapTable; labels use the theme's bold UI weight.
func _apply_paper_colors() -> void:
	for key in ["paper", "paper_dark", "ink", "water"]:
		var value: Variant = world_theme.style("MapTable", key, null) if world_theme != null else null
		if value is Color: _map_material.set_shader_parameter(key, Vector3(value.r, value.g, value.b))
	var pawn: Variant = world_theme.style("MapTable", "pawn", null) if world_theme != null else null
	_pawn_mat.albedo_color = pawn if pawn is Color else Color("2c4f9e")


func _style_place_label(label: Label3D) -> void:
	if world_theme != null: label.font = world_theme.bold_font()
	var ink: Variant = world_theme.style("MapTable", "label", null) if world_theme != null else null
	label.modulate = ink if ink is Color else Color("2a1609")


func configure(props: Dictionary) -> void:
	_ensure_built()
	_props = _props.duplicate(true)
	for key in props.keys():
		_props[key] = props[key]
	_sync_exports_from_props()
	var next_key := JSON.stringify(_props.get("nodes", [])) + "|" + JSON.stringify(_props.get("paths", []))
	if next_key != _structure_key:
		_structure_key = next_key
		_rebuild_map()
	var next_current := str(_props.get("current", ""))
	if next_current != _current_node and not next_current.is_empty():
		var previous := _current_node
		_current_node = next_current
		_move_figurine(previous, _current_node)


func appear() -> void:
	_ensure_built()
	if Engine.is_editor_hint():
		visible = true
		_map_root.scale = Vector3.ONE
		_map_root.rotation.z = 0.0
		_node_root.visible = true
		_path_root.visible = true
		_figurine.visible = true
		return
	visible = true
	_map_root.scale = Vector3(0.04, 1.0, 1.0)
	_map_root.rotation.z = 0.0
	_node_root.visible = false
	_path_root.visible = false
	_figurine.visible = false
	sfx.emit("map_unroll")
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_map_root, "scale:x", 1.0, 0.45)
	tween.tween_callback(func() -> void:
		_node_root.visible = true
		_path_root.visible = true
		_figurine.visible = true
		_pop_nodes()
	)


func disappear() -> void:
	if Engine.is_editor_hint():
		queue_free()
		return
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_map_root, "scale:x", 0.02, 0.22)
	tween.parallel().tween_property(self, "position:y", position.y - 0.1, 0.22)
	tween.chain().tween_callback(queue_free)


func set_focused(on: bool) -> void:
	_focused = on
	if Engine.is_editor_hint():
		_map_material.set_shader_parameter("glow", 1.0 if on else 0.0)
		return
	create_tween().tween_method(func(v: float) -> void:
		_map_material.set_shader_parameter("glow", v)
	, float(_map_material.get_shader_parameter("glow")), 1.0 if on else 0.0, 0.14)


func _unhandled_input(event: InputEvent) -> void:
	if not _focused:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		var pick := _hovered_node if not _hovered_node.is_empty() else _current_node
		if not pick.is_empty():
			_emit_pick(pick)


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_font = _load_font(FONT_PATH)
	_font_sc = _load_font(FONT_SC_PATH)
	_build_map_surface()
	_apply_paper_colors()
	_build_figurine()
	_build_root_interaction()
	_rebuild_map()


func _noise_tex(seed_value: int, freq: float, octaves := 5) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.frequency = freq
	noise.seed = seed_value
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	return tex


func _build_map_surface() -> void:
	add_child(_map_root)
	var plane := PlaneMesh.new()
	plane.size = MAP_SIZE
	plane.subdivide_width = 40
	plane.subdivide_depth = 2
	_map_mesh.mesh = plane
	_map_mesh.position = Vector3(0, MAP_Y, 0)
	var shader := Shader.new()
	shader.code = MAP_SHADER
	_map_material.shader = shader
	_map_material.set_shader_parameter("map_size", MAP_SIZE)
	_map_material.set_shader_parameter("glow", 0.0)
	_map_material.set_shader_parameter("blotch", _noise_tex(2718, 0.008))
	_map_material.set_shader_parameter("fine", _noise_tex(41, 0.05, 3))
	_map_mesh.material_override = _map_material
	_map_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_map_root.add_child(_map_mesh)
	# Wooden scroll rods at both ends; they slide apart as the map unrolls.
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("5a3a24")
	wood.roughness = 0.6
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("c9a24c")
	brass.metallic = 0.8
	brass.roughness = 0.3
	for side in [-1.0, 1.0]:
		var rod := MeshInstance3D.new()
		var rod_mesh := CylinderMesh.new()
		rod_mesh.top_radius = 0.022
		rod_mesh.bottom_radius = 0.022
		rod_mesh.height = MAP_SIZE.y + 0.1
		rod_mesh.radial_segments = 14
		rod.mesh = rod_mesh
		rod.rotation.x = PI * 0.5
		rod.position = Vector3(side * (MAP_SIZE.x * 0.5 + 0.012), MAP_Y + 0.008, 0)
		rod.material_override = wood
		rod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_map_root.add_child(rod)
		for end in [-1.0, 1.0]:
			var cap := MeshInstance3D.new()
			var cap_mesh := SphereMesh.new()
			cap_mesh.radius = 0.03
			cap_mesh.height = 0.05
			cap.mesh = cap_mesh
			cap.position = Vector3(side * (MAP_SIZE.x * 0.5 + 0.012), MAP_Y + 0.008, end * (MAP_SIZE.y * 0.5 + 0.05))
			cap.material_override = brass
			_map_root.add_child(cap)
	_map_root.add_child(_path_root)
	_map_root.add_child(_node_root)


func _build_figurine() -> void:
	var lacquer := _pawn_mat
	lacquer.albedo_color = Color("2c4f9e")
	lacquer.roughness = 0.25
	lacquer.clearcoat_enabled = true
	lacquer.clearcoat = 0.8
	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.03
	base_mesh.bottom_radius = 0.038
	base_mesh.height = 0.014
	base.mesh = base_mesh
	base.position = Vector3(0, 0.007, 0)
	base.material_override = lacquer
	_figurine.add_child(base)
	var body := MeshInstance3D.new()
	var body_mesh := CylinderMesh.new()
	body_mesh.top_radius = 0.009
	body_mesh.bottom_radius = 0.027
	body_mesh.height = 0.075
	body.mesh = body_mesh
	body.position = Vector3(0, 0.05, 0)
	body.material_override = lacquer
	_figurine.add_child(body)
	var collar := MeshInstance3D.new()
	var collar_mesh := TorusMesh.new()
	collar_mesh.inner_radius = 0.012
	collar_mesh.outer_radius = 0.021
	collar.mesh = collar_mesh
	collar.position = Vector3(0, 0.086, 0)
	collar.material_override = lacquer
	_figurine.add_child(collar)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.02
	head_mesh.height = 0.04
	head.mesh = head_mesh
	head.position = Vector3(0, 0.104, 0)
	head.material_override = lacquer
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_figurine.add_child(head)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_map_root.add_child(_figurine)


func _build_root_interaction() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(MAP_SIZE.x + 0.1, 0.3, MAP_SIZE.y + 0.1)
	shape.shape = box
	shape.position = Vector3(0, 0.12, 0)
	_hit.add_child(shape)
	_hit.input_ray_pickable = true
	_hit.mouse_entered.connect(func() -> void:
		set_focused(true)
	)
	_hit.mouse_exited.connect(func() -> void:
		set_focused(false)
	)
	add_child(_hit)


func _rebuild_map() -> void:
	for child in _path_root.get_children():
		child.queue_free()
	for child in _node_root.get_children():
		child.queue_free()
	_node_points.clear()
	_node_markers.clear()
	var nodes := _props.get("nodes", [])
	if not nodes is Array or nodes.is_empty():
		return
	var min_x := 1e20
	var max_x := -1e20
	var min_y := 1e20
	var max_y := -1e20
	for node_data in nodes:
		if not node_data is Dictionary:
			continue
		var nx := float(node_data.get("x", 0.0))
		var ny := float(node_data.get("y", 0.0))
		min_x = minf(min_x, nx)
		max_x = maxf(max_x, nx)
		min_y = minf(min_y, ny)
		max_y = maxf(max_y, ny)
	var range_x := maxf(0.001, max_x - min_x)
	var range_y := maxf(0.001, max_y - min_y)
	for node_data in nodes:
		if not node_data is Dictionary:
			continue
		var id := str(node_data.get("id", ""))
		if id.is_empty():
			continue
		var px := ((float(node_data.get("x", 0.0)) - min_x) / range_x - 0.5) * SPAN.x
		var pz := ((float(node_data.get("y", 0.0)) - min_y) / range_y - 0.5) * SPAN.y
		var point := Vector3(px, MAP_Y + 0.003, pz)
		_node_points[id] = point
		_make_node_marker(id, str(node_data.get("name", id)), str(node_data.get("kind", "road")), point)
	_rebuild_paths()
	var configured_current := str(_props.get("current", ""))
	if configured_current.is_empty():
		configured_current = str((_props.get("nodes", [{}]) as Array)[0].get("id", ""))
	_current_node = configured_current
	if _node_points.has(_current_node):
		_figurine.position = _node_points[_current_node] + FIGURINE_OFFSET


func _pop_nodes() -> void:
	if Engine.is_editor_hint():
		for marker in _node_markers.values():
			(marker as Node3D).scale = Vector3.ONE
		return
	var i := 0
	for marker in _node_markers.values():
		var m := marker as Node3D
		m.scale = Vector3.ONE * 0.01
		create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(m, "scale", Vector3.ONE, 0.3).set_delay(0.08 * i)
		i += 1


func _mat(color: Color, rough := 0.85, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metallic
	return m


func _part(root: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	return mi


func _cyl(top: float, bottom: float, height: float, seg := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = seg
	c.rings = 1
	return c


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _roof(width: float, height: float, depth: float) -> ArrayMesh:
	# Triangular prism along Z.
	var hw := width * 0.5
	var hd := depth * 0.5
	var v := [Vector3(-hw, 0, -hd), Vector3(hw, 0, -hd), Vector3(0, height, -hd), Vector3(-hw, 0, hd), Vector3(hw, 0, hd), Vector3(0, height, hd)]
	var tris := [[0, 2, 1], [3, 4, 5], [0, 3, 5], [0, 5, 2], [1, 2, 5], [1, 5, 4], [0, 1, 4], [0, 4, 3]]
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	for t in tris:
		var a: Vector3 = v[t[0]]
		var b: Vector3 = v[t[1]]
		var c: Vector3 = v[t[2]]
		var n := (b - a).cross(c - a).normalized()
		var centroid := (a + b + c) / 3.0 - Vector3(0, height * 0.3, 0)
		if n.dot(centroid) < 0.0:
			var tmp := b
			b = c
			c = tmp
			n = -n
		# Godot front faces are clockwise
		positions.append_array([a, c, b])
		normals.append_array([n, n, n])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_node_marker(id: String, title: String, kind: String, point: Vector3) -> void:
	var marker := Node3D.new()
	marker.name = "Node_" + id
	marker.position = point
	_node_root.add_child(marker)
	_node_markers[id] = marker

	var landmark := _landmark(kind)
	marker.add_child(landmark)

	# Ink "x" ring that marks the spot on the paper.
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.052
	torus.outer_radius = 0.058
	torus.rings = 24
	torus.ring_segments = 4
	ring.mesh = torus
	ring.scale = Vector3(1, 0.1, 1)
	ring.position = Vector3(0, 0.001, 0)
	ring.material_override = _mat(Color("2a160a"), 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_child(ring)

	var label := Label3D.new()
	label.text = title.substr(0, 20)
	label.font = _font_sc
	label.font_size = 64
	label.pixel_size = 0.00125
	label.modulate = Color("2a1609")
	label.set_meta("openui_theme_skip", true)
	_style_place_label(label)
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	label.position = Vector3(0, 0.002, 0.095)
	# keep the lettering on the sheet: a place near the edge writes its name inward
	if label.font != null:
		var half := label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, -1, label.font_size).x * label.pixel_size * 0.5
		var limit := MAP_SIZE.x * 0.5 - 0.05
		if half < limit: label.position.x = clampf(point.x, -limit + half, limit - half) - point.x
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	marker.add_child(label)

	var area := Area3D.new()
	area.input_ray_pickable = true
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.085
	shape.shape = sphere
	area.add_child(shape)
	area.mouse_entered.connect(func() -> void:
		_hover_node(id, true)
	)
	area.mouse_exited.connect(func() -> void:
		_hover_node(id, false)
	)
	area.input_event.connect(func(_camera: Camera3D, event: InputEvent, _pos: Vector3, _normal: Vector3, _shape_idx: int) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_emit_pick(id)
	)
	marker.add_child(area)


func _landmark(kind: String) -> Node3D:
	var root := Node3D.new()
	var stone := _mat(Color("a9a398"), 0.9)
	var wall := _mat(Color("d9c9a3"), 0.9)
	var roof_red := _mat(Color("9b3a2c"), 0.85)
	roof_red.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wood := _mat(Color("6b4a2f"), 0.85)
	match kind.to_lower():
		"tree", "forest":
			var bark := _mat(Color("5d3a22"), 0.9)
			var leaf_a := _mat(Color("3b7a3e"), 0.85)
			var leaf_b := _mat(Color("2f6a37"), 0.85)
			for spec in [[Vector3(0, 0, 0), 1.0], [Vector3(-0.05, 0, 0.025), 0.75], [Vector3(0.045, 0, 0.03), 0.65]]:
				var t := Node3D.new()
				t.position = spec[0]
				var k: float = spec[1]
				_part(t, _cyl(0.007 * k, 0.01 * k, 0.04 * k, 8), bark, Vector3(0, 0.02 * k, 0))
				for tier in 3:
					_part(t, _cyl(0.0, (0.042 - tier * 0.008) * k, 0.06 * k, 9), leaf_a if tier % 2 == 0 else leaf_b, Vector3(0, (0.06 + tier * 0.035) * k, 0))
				root.add_child(t)
		"tower", "keep":
			_part(root, _cyl(0.034, 0.042, 0.1, 12), stone, Vector3(0, 0.05, 0))
			_part(root, _cyl(0.046, 0.04, 0.02, 12), stone, Vector3(0, 0.108, 0))
			for i in 8:
				var a := float(i) / 8.0 * TAU
				_part(root, _box(Vector3(0.012, 0.014, 0.012)), stone, Vector3(cos(a) * 0.04, 0.126, sin(a) * 0.04))
			_part(root, _cyl(0.0, 0.034, 0.07, 12), roof_red, Vector3(0, 0.15, 0))
			_part(root, _cyl(0.0015, 0.0015, 0.05, 6), wood, Vector3(0, 0.205, 0))
			_part(root, _box(Vector3(0.026, 0.014, 0.002)), _mat(Color("c8302d"), 0.6), Vector3(0.014, 0.218, 0))
			_part(root, _box(Vector3(0.012, 0.022, 0.003)), _mat(Color("2b1d14"), 1.0), Vector3(0, 0.014, 0.04))
			_part(root, _box(Vector3(0.1, 0.03, 0.02)), stone, Vector3(0.0, 0.015, -0.05))
		"cave", "dungeon":
			var rock := _mat(Color("6c675f"), 0.95)
			var dark := _mat(Color("0c0a0c"), 1.0)
			_part(root, SphereMesh.new(), rock, Vector3(0, 0.025, 0), Vector3.ZERO, Vector3(0.12, 0.09, 0.1)).mesh = _dome()
			_part(root, SphereMesh.new(), rock, Vector3(-0.055, 0.015, 0.02), Vector3.ZERO, Vector3(0.06, 0.05, 0.06)).mesh = _dome()
			_part(root, SphereMesh.new(), rock, Vector3(0.05, 0.012, -0.015), Vector3.ZERO, Vector3(0.05, 0.04, 0.05)).mesh = _dome()
			_part(root, _cyl(0.026, 0.026, 0.004, 14), dark, Vector3(0, 0.02, 0.042), Vector3(PI * 0.5, 0, 0), Vector3(1, 1, 1.3))
			for x in [-0.03, 0.03]:
				_part(root, _cyl(0.0, 0.006, 0.028, 6), rock, Vector3(x, 0.014, 0.06))
		"city", "town", "village":
			var specs := [
				[Vector3(-0.03, 0, 0.0), Vector3(0.04, 0.035, 0.05), 0.0],
				[Vector3(0.03, 0, 0.012), Vector3(0.045, 0.04, 0.04), 0.4],
				[Vector3(0.0, 0, -0.04), Vector3(0.05, 0.03, 0.035), -0.2],
				[Vector3(-0.015, 0, 0.045), Vector3(0.032, 0.028, 0.03), 0.8],
			]
			for spec in specs:
				var house := Node3D.new()
				house.position = spec[0]
				house.rotation.y = spec[2]
				var sz: Vector3 = spec[1]
				_part(house, _box(sz), wall, Vector3(0, sz.y * 0.5, 0))
				_part(house, _roof(sz.x + 0.01, sz.y * 0.7, sz.z + 0.008), roof_red, Vector3(0, sz.y, 0))
				root.add_child(house)
			_part(root, _cyl(0.014, 0.016, 0.07, 10), stone, Vector3(0.0, 0.035, -0.07))
			_part(root, _cyl(0.0, 0.019, 0.04, 10), roof_red, Vector3(0.0, 0.09, -0.07))
		_:
			# standing stone
			_part(root, _box(Vector3(0.03, 0.09, 0.02)), stone, Vector3(0, 0.045, 0), Vector3(0, 0.4, 0.06))
			_part(root, _box(Vector3(0.026, 0.06, 0.02)), stone, Vector3(0.04, 0.03, 0.01), Vector3(0, -0.3, -0.1))
			_part(root, _box(Vector3(0.026, 0.05, 0.02)), stone, Vector3(-0.04, 0.025, 0.01), Vector3(0, 0.2, 0.12))
	root.scale = Vector3.ONE * 0.95
	return root


func _dome() -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 10
	m.rings = 5
	m.is_hemisphere = true
	return m


func _rebuild_paths() -> void:
	var dot_mesh := _cyl(0.0105, 0.0105, 0.0012, 10)
	var ink := _mat(Color("8a2a1c"), 0.9)
	ink.emission_enabled = true
	ink.emission = Color("5a1408")
	ink.emission_energy_multiplier = 0.2
	for edge in _props.get("paths", []):
		if not edge is Array or edge.size() < 2:
			continue
		var from := str(edge[0])
		var to := str(edge[1])
		if not _node_points.has(from) or not _node_points.has(to):
			continue
		var start: Vector3 = _node_points[from]
		var finish: Vector3 = _node_points[to]
		var segment := finish - start
		var side := Vector3(-segment.z, 0, segment.x).normalized()
		var bend := side * (0.05 if (hash(from + to) % 2) == 0 else -0.05)
		var steps := maxi(4, int(segment.length() / 0.034))
		# Skip the stretch hidden under the landmarks at both ends.
		for i in range(1, steps):
			var t := float(i) / float(steps)
			var pos := start.lerp(finish, t) + bend * sin(t * PI)
			if pos.distance_to(start) < 0.075 or pos.distance_to(finish) < 0.075:
				continue
			var dot := MeshInstance3D.new()
			dot.mesh = dot_mesh
			dot.material_override = ink
			dot.position = pos + Vector3(0, 0.0006, 0)
			dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_path_root.add_child(dot)


func _hover_node(id: String, on: bool) -> void:
	var marker := _node_markers.get(id) as Node3D
	if marker == null:
		return
	if on:
		_hovered_node = id
		sfx.emit("map_hover")
	else:
		if _hovered_node == id:
			_hovered_node = ""
	var target_y := (_node_points[id] as Vector3).y + (0.03 if on else 0.0)
	create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(marker, "position:y", target_y, 0.16)


func _emit_pick(id: String) -> void:
	sfx.emit("map_pick")
	activated.emit({
		"action": _props.get("action"),
		"node": id,
	})


func _move_figurine(from_id: String, to_id: String) -> void:
	if not _node_points.has(to_id):
		return
	if from_id.is_empty() or not _node_points.has(from_id):
		_figurine.position = _node_points[to_id] + FIGURINE_OFFSET
		return
	if Engine.is_editor_hint():
		_figurine.position = _node_points[to_id] + FIGURINE_OFFSET
		return
	var route := _find_route(from_id, to_id)
	if route.is_empty():
		route = [to_id]
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var current := _figurine.position
	for node_id in route:
		var next := (_node_points[node_id] as Vector3) + FIGURINE_OFFSET 
		var apex := current.lerp(next, 0.5) + Vector3(0, 0.07, 0)
		tween.tween_property(_figurine, "position", apex, 0.12)
		tween.tween_property(_figurine, "position", next, 0.14)
		current = next
	sfx.emit("map_hop")


func _find_route(start_id: String, end_id: String) -> Array[String]:
	if start_id == end_id:
		return [end_id]
	var graph := {}
	for edge in _props.get("paths", []):
		if not edge is Array or edge.size() < 2:
			continue
		var a := str(edge[0])
		var b := str(edge[1])
		if not graph.has(a):
			graph[a] = []
		if not graph.has(b):
			graph[b] = []
		(graph[a] as Array).append(b)
		(graph[b] as Array).append(a)
	var queue: Array[String] = [start_id]
	var visited := {start_id: true}
	var parent := {}
	while not queue.is_empty():
		var current := queue.pop_front()
		for next in graph.get(current, []):
			var node := str(next)
			if visited.has(node):
				continue
			visited[node] = true
			parent[node] = current
			if node == end_id:
				var route: Array[String] = [end_id]
				var cursor := end_id
				while parent.has(cursor):
					cursor = str(parent[cursor])
					if cursor == start_id:
						break
					route.push_front(cursor)
				return route
			queue.append(node)
	return [end_id]


func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	return ThemeDB.fallback_font


func _editor_reconfigure() -> void:
	if not Engine.is_editor_hint() or _syncing_exports:
		return
	configure(_props_from_exports())


func _sync_exports_from_props() -> void:
	_syncing_exports = true
	nodes = _props.get("nodes", nodes) if _props.get("nodes", nodes) is Array else []
	paths = _props.get("paths", paths) if _props.get("paths", paths) is Array else []
	current = str(_props.get("current", current))
	action = _props.get("action", action) if _props.get("action", action) is Dictionary else {}
	_syncing_exports = false


func _props_from_exports() -> Dictionary:
	return {
		"nodes": nodes,
		"paths": paths,
		"current": current,
		"action": action,
	}
