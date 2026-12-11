extends RefCounted

## Shared builders for the sci-fi theme: palette, fonts, hologram / panel / solid materials,
## faceted low-poly meshes built from primitives, and the materialize / glitch tweens.
## Everything is created in code so a theme switch never touches a .tscn.

const HOLO_SHADER := preload("res://addons/openui/world3d/themes/scifi/shaders/holo.gdshader")
const HOLO_DEPTH_SHADER := preload("res://addons/openui/world3d/themes/scifi/shaders/holo_depth.gdshader")
const PANEL_SHADER := preload("res://addons/openui/world3d/themes/scifi/shaders/holo_panel.gdshader")
const GRID_SHADER := preload("res://addons/openui/world3d/themes/scifi/shaders/holo_grid.gdshader")
const BEAM_SHADER := preload("res://addons/openui/world3d/themes/scifi/shaders/beam.gdshader")
const FONT_DISPLAY := preload("res://addons/openui/world3d/themes/scifi/fonts/ChakraPetch-Bold.ttf")
const FONT_TEXT := preload("res://addons/openui/world3d/themes/scifi/fonts/ChakraPetch-Regular.ttf")
const FONT_MONO := preload("res://addons/openui/world3d/themes/scifi/fonts/JetBrainsMono.ttf")
const TEX_DIR := "res://addons/openui/world3d/themes/scifi/textures/"

const VOID := Color("05080f")
const DEEP := Color("0b1020")
const STEEL := Color("2a3550")
const HULL := Color("c3cfdf")
const CYAN := Color("3fe0e8")
const ICE := Color("eaf6ff")
const MUTED := Color("7c8ba6")
const AMBER := Color("ff9f2e")  # the one warm colour: hostiles, damage, warnings

static var _textures: Dictionary = {}
static var _solids: Dictionary = {}
static var _meshes: Dictionary = {}


static func color(theme: Resource, key: String, fallback: Color) -> Color:
	if theme != null and theme.has_method("color"): return theme.call("color", key, fallback)
	return fallback


static func cyan(theme: Resource) -> Color: return color(theme, "accent", CYAN)
static func ice(theme: Resource) -> Color: return color(theme, "ink", ICE)
static func amber(theme: Resource) -> Color: return color(theme, "danger", AMBER)


static func tex(name: String) -> Texture2D:
	if _textures.has(name): return _textures[name]
	var path := TEX_DIR + name + ".png"
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_textures[name] = texture
	return texture


# ------------------------------------------------------------------ materials

static func holo(tint: Color, intensity := 1.0, body := 0.16) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = HOLO_SHADER
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("edge_tint", tint.lerp(Color.WHITE, 0.75))
	mat.set_shader_parameter("intensity", intensity)
	mat.set_meta("rest_intensity", intensity)
	mat.set_shader_parameter("body", body)
	# tweened uniforms must exist on the material before a Tween can animate them
	mat.set_shader_parameter("reveal", 1.0)
	mat.set_shader_parameter("glitch", 0.0)
	return mat


## A real model's projection reads as one shell, not an X-ray of every overlapping part: a
## depth-only pass goes first (this material, used as the override) and `lit` (a holo()
## material, smooth-normalled and key-lit here) follows as its next_pass. Keep the two in step
## with sync_holo() while a tween drives the lit pass.
static func holo_solid(lit: ShaderMaterial, world_space := false) -> ShaderMaterial:
	lit.set_shader_parameter("smooth_normals", 0.85)
	lit.set_shader_parameter("key_light", 1.0)
	lit.set_shader_parameter("world_reveal", world_space)
	lit.render_priority = 0
	var depth := ShaderMaterial.new()
	depth.shader = HOLO_DEPTH_SHADER
	depth.render_priority = -1
	depth.next_pass = lit
	sync_holo(depth)
	return depth


const HOLO_SYNCED := ["reveal", "reveal_bottom", "reveal_top", "world_reveal", "glitch"]


static func sync_holo(depth: ShaderMaterial) -> void:
	var lit := depth.next_pass as ShaderMaterial
	if lit == null: return
	for key in HOLO_SYNCED:
		var value: Variant = lit.get_shader_parameter(key)
		if value != null: depth.set_shader_parameter(key, value)


static func panel(size: Vector2, tint: Color, options := {}) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PANEL_SHADER
	mat.render_priority = int(options.get("priority", 1))
	mat.set_shader_parameter("world_size", size)
	mat.set_shader_parameter("line", tint)
	mat.set_shader_parameter("tick", options.get("tick", ICE))
	mat.set_shader_parameter("fill", options.get("fill", Color(0.027, 0.055, 0.106, 0.8)))
	mat.set_shader_parameter("chamfer", float(options.get("chamfer", minf(size.x, size.y) * 0.16)))
	mat.set_shader_parameter("tick_length", float(options.get("tick_length", minf(size.x, size.y) * 0.22)))
	mat.set_shader_parameter("border", float(options.get("border", 0.0035)))
	mat.set_shader_parameter("header", float(options.get("header", 0.0)))
	mat.set_shader_parameter("glow", float(options.get("glow", 1.6)))
	mat.set_shader_parameter("reveal", 1.0)
	mat.set_shader_parameter("glitch", 0.0)
	mat.set_shader_parameter("fade", 1.0)
	return mat


static func grid(extent: Vector2, base: Color, line: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GRID_SHADER
	mat.set_shader_parameter("extent", extent)
	mat.set_shader_parameter("base", base)
	mat.set_shader_parameter("line", line)
	return mat


static func beam(tint: Color, strength := 0.35) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BEAM_SHADER
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("strength", strength)
	return mat


## Matte low-poly paint. Cached: the same colour is the same material everywhere.
static func solid(c: Color, roughness := 0.62, metallic := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f" % [c.to_html(), roughness, metallic]
	if _solids.has(key): return _solids[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.roughness = roughness
	mat.metallic = metallic
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	_solids[key] = mat
	return mat


## Self-lit trim: light strips, lenses, blade edges. Energy > 1 so it catches the bloom.
static func emissive(c: Color, energy := 2.2) -> StandardMaterial3D:
	var key := "e|%s|%.2f" % [c.to_html(), energy]
	if _solids.has(key): return _solids[key]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = energy
	# unshaded ignores emission, so push the albedo into HDR for the glow pass
	mat.albedo_color = Color(c.r * energy * 0.7, c.g * energy * 0.7, c.b * energy * 0.7)
	_solids[key] = mat
	return mat


# ------------------------------------------------------------------ text

static func font(theme: Resource, display := true) -> Font:
	if theme != null and theme.has_method("font"): return theme.call("font", display)
	return FONT_DISPLAY if display else FONT_MONO


static func label(text: String, size: int, pixel: float, f: Font, tint: Color, width := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = f
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = tint
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.render_priority = 6
	l.outline_render_priority = 5
	l.no_depth_test = false
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.width = width / pixel
	return l


## Shrinks a label until it fits a width in metres.
static func fit(l: Label3D, max_size: int, max_width: float, min_size := 18) -> void:
	var f := l.font if l.font != null else ThemeDB.fallback_font
	var s := max_size
	while s > min_size and f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, -1, s).x * l.pixel_size > max_width: s -= 2
	l.font_size = s


static func text_width(l: Label3D) -> float:
	var f := l.font if l.font != null else ThemeDB.fallback_font
	return f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x * l.pixel_size


static func humanize(key: String) -> String:
	var words: Array[String] = []
	for w in key.replace("-", "_").replace(" ", "_").split("_", false): words.append(w.capitalize())
	return " ".join(words)


# ------------------------------------------------------------------ flat quads

## A panel quad in its own plane (XY), origin at the centre.
static func quad(size: Vector2, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mesh.mesh = q
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh


## A strip of light lying on the table (XZ), origin at the centre.
static func floor_strip(size: Vector2, mat: Material, lift := 0.003) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = size
	mesh.mesh = p
	mesh.material_override = mat
	mesh.position.y = lift
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh


# ------------------------------------------------------------------ faceted meshes

static func box(size: Vector3) -> Mesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func prism(size: Vector3, left := 0.5) -> Mesh:
	var m := PrismMesh.new()
	m.size = size
	m.left_to_right = left
	return m


static func cyl(top: float, bottom: float, height: float, segments := 6) -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = segments
	m.rings = 1
	return m


static func ball(radius: float, segments := 6, rings := 3, height := -1.0) -> Mesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0 if height < 0.0 else height
	m.radial_segments = segments
	m.rings = rings
	return m


static func ring(inner: float, outer: float, segments := 12, sides := 4) -> Mesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = segments
	m.ring_segments = sides
	return m


static func xf(pos: Vector3, rot_deg := Vector3.ZERO, scl := Vector3.ONE) -> Transform3D:
	var b := Basis.from_euler(rot_deg * (PI / 180.0)).scaled(scl)
	return Transform3D(b, pos)


## Merge [mesh, transform] pieces into one mesh with flat per-face normals.
static func merge(pieces: Array) -> ArrayMesh:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	for piece in pieces:
		var mesh: Mesh = piece[0]
		var t: Transform3D = piece[1]
		for s in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var count := idx.size() if idx.size() > 0 else verts.size()
			for i in range(0, count, 3):
				var a := t * verts[idx[i] if idx.size() > 0 else i]
				var b := t * verts[idx[i + 1] if idx.size() > 0 else i + 1]
				var c := t * verts[idx[i + 2] if idx.size() > 0 else i + 2]
				var n := (c - a).cross(b - a)
				if n.length_squared() < 1e-14: continue
				n = n.normalized()
				positions.append_array([a, b, c])
				normals.append_array([n, n, n])
	var out := ArrayMesh.new()
	if positions.is_empty(): return out
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = positions
	arr[Mesh.ARRAY_NORMAL] = normals
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


static func cached(key: String, builder: Callable) -> ArrayMesh:
	if not _meshes.has(key): _meshes[key] = builder.call()
	return _meshes[key]


## A textured model keeps its surface in the projection: the lit pass samples the model's own
## base colour, normal and emission maps (the first textured surface's). Call before
## project_model() replaces the model's materials.
static func holo_detail(lit: ShaderMaterial, model: Node, amount := 1.0) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null: continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s) as StandardMaterial3D
			if mat == null or mat.albedo_texture == null: continue
			lit.set_shader_parameter("detail", amount)
			lit.set_shader_parameter("detail_albedo", mat.albedo_texture)
			if mat.normal_enabled and mat.normal_texture != null:
				lit.set_shader_parameter("detail_normal", mat.normal_texture)
				lit.set_shader_parameter("has_normal_map", true)
			if mat.emission_enabled and mat.emission_texture != null:
				lit.set_shader_parameter("detail_glow", mat.emission_texture)
			return


## Every mesh of an instanced model drawn with one projection material, casting no shadow.
static func project_model(model: Node, mat: Material) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false) + ([model] if model is MeshInstance3D else []):
		var mi := node as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func mesh_node(mesh: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	return node


# ------------------------------------------------------------------ tweens

## Climb a hologram's reveal line from its feet to its head.
static func materialize(owner: Node, mat: ShaderMaterial, delay := 0.0, duration := 0.7) -> Tween:
	mat.set_shader_parameter("reveal", 0.0)
	var tween := owner.create_tween()
	if delay > 0.0: tween.tween_interval(delay)
	tween.tween_property(mat, "shader_parameter/reveal", 1.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	return tween


## A readout prints top to bottom; its lettering fades in behind the scan line.
static func print_in(owner: Node, mat: ShaderMaterial, labels: Array, delay := 0.0, duration := 0.45) -> Tween:
	mat.set_shader_parameter("reveal", 0.0)
	for l in labels:
		if is_instance_valid(l): (l as Label3D).modulate.a = 0.0
	var tween := owner.create_tween()
	if delay > 0.0: tween.tween_interval(delay)
	tween.tween_property(mat, "shader_parameter/reveal", 1.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.set_parallel(true)
	for l in labels:
		if is_instance_valid(l): tween.tween_property(l, "modulate:a", 1.0, 0.18).set_delay(duration * 0.55)
	return tween


static func glitch(owner: Node, mat: ShaderMaterial, strength := 0.8, duration := 0.32) -> Tween:
	var tween := owner.create_tween()
	tween.tween_property(mat, "shader_parameter/glitch", strength, 0.04)
	tween.tween_property(mat, "shader_parameter/glitch", strength * 0.35, duration * 0.4)
	tween.tween_property(mat, "shader_parameter/glitch", 0.0, duration * 0.6)
	return tween
