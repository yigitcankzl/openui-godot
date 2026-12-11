extends RefCounted

## Shared builders for the paper theme: cutout sheets on hinges, lettering, materials.
## Everything is created in code so a theme switch never touches a .tscn.

const DIR := "res://addons/openui/world3d/themes/paper/"
const CUTOUT_SHADER := preload("res://addons/openui/world3d/themes/paper/shaders/paper_cutout.gdshader")
const GRAIN := preload("res://addons/openui/world3d/themes/paper/textures/paper_grain.png")
const GRAIN_NORMAL := preload("res://addons/openui/world3d/themes/paper/textures/paper_normal.png")
const FONT_DISPLAY := preload("res://addons/openui/world3d/themes/paper/fonts/DMSerifDisplay-Regular.ttf")
const FONT_ITALIC := preload("res://addons/openui/world3d/themes/paper/fonts/DMSerifDisplay-Italic.ttf")
const FONT_BODY := preload("res://addons/openui/world3d/themes/paper/fonts/Karla.ttf")

const PAPER := Color("f2e8d5")
const SHADOW_PAPER := Color("d8cbb0")
const INK := Color("1b1a17")
const VERMILION := Color("d9381e")

## Cut-outs rendered from models in colour (tools/paper_art/render_models.gd + ink_pass.py);
## everything else is drawn in ink and paper only.
const COLOUR_ART := ["enemy_", "item_", "prop_", "land_"]
const INK_ONLY := ["prop_river", "prop_ground", "land_river", "land_pawn"]

static var _textures: Dictionary = {}
static var _plain: ImageTexture


static func tex(name: String) -> Texture2D:
	if _textures.has(name): return _textures[name]
	var path := DIR + "cutouts/%s.png" % name
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_textures[name] = texture
	return texture


## A white card with a hard rectangular cut, for banners and slips.
static func plain() -> Texture2D:
	if _plain == null:
		var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		_plain = ImageTexture.create_from_image(image)
	return _plain


static func material(art: Texture2D, world_size: Vector2, theme: Resource = null) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CUTOUT_SHADER
	mat.set_shader_parameter("art", art if art != null else plain())
	mat.set_shader_parameter("grain", GRAIN)
	mat.set_shader_parameter("grain_normal", GRAIN_NORMAL)
	mat.set_shader_parameter("world_size", world_size)
	mat.set_shader_parameter("paper_color", color(theme, "surface", PAPER))
	mat.set_shader_parameter("back_color", color(theme, "paper_shadow", SHADOW_PAPER))
	mat.set_shader_parameter("ink_color", color(theme, "ink", INK))
	mat.set_shader_parameter("accent_color", color(theme, "accent", VERMILION))
	mat.set_shader_parameter("colour_art", 1.0 if is_colour_art(art) else 0.0)
	return mat


static func is_colour_art(art: Texture2D) -> bool:
	if art == null: return false
	var file := art.resource_path.get_file().get_basename()
	if INK_ONLY.has(file): return false
	for prefix in COLOUR_ART:
		if file.begins_with(prefix): return true
	return false


static func color(theme: Resource, key: String, fallback: Color) -> Color:
	if theme != null and theme.has_method("color"): return theme.call("color", key, fallback)
	return fallback


## A standing sheet: returns {hinge, front, edge, size}. The hinge sits at the bottom
## edge; rotate hinge.rotation.x from -PI/2 (flat on the page) to 0 (standing).
static func sheet(art: Texture2D, height: float, theme: Resource = null, thickness := 0.006, max_width := 0.0) -> Dictionary:
	var aspect := 1.0
	if art != null and art.get_height() > 0: aspect = float(art.get_width()) / float(art.get_height())
	var size := Vector2(height * aspect, height)
	if max_width > 0.0 and size.x > max_width: size = Vector2(max_width, max_width / aspect)
	var hinge := Node3D.new()
	hinge.name = "Hinge"
	var front := MeshInstance3D.new()
	front.name = "Sheet"
	var quad := QuadMesh.new()
	quad.size = size
	front.mesh = quad
	front.position = Vector3(0, size.y * 0.5, 0)
	front.material_override = material(art, size, theme)
	front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	hinge.add_child(front)
	var edge := MeshInstance3D.new()
	edge.name = "CutEdge"
	edge.mesh = quad
	edge.position = Vector3(0.0, size.y * 0.5 - thickness * 0.3, -thickness)
	var edge_mat := material(art, size, theme)
	edge_mat.set_shader_parameter("edge", 1.0)
	edge.material_override = edge_mat
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hinge.add_child(edge)
	return {"hinge": hinge, "front": front, "edge": edge, "size": size}


## A sheet lying flat on the page (map, tray, slips). Origin at its centre.
static func flat(art: Texture2D, size: Vector2, theme: Resource = null, lift := 0.002) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = size
	mesh.mesh = plane
	mesh.position.y = lift
	mesh.material_override = material(art, size, theme)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mesh


## The folded tab glued to the page under a standee, so pieces never float.
static func tab(width: float, depth: float, theme: Resource = null) -> MeshInstance3D:
	var mesh := flat(plain(), Vector2(width, depth), theme, 0.0015)
	mesh.position.z = -depth * 0.5
	(mesh.material_override as ShaderMaterial).set_shader_parameter("paper_color", color(theme, "paper_shadow", SHADOW_PAPER))
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh


static func label(text: String, size: int, pixel: float, theme: Resource = null, display := true, width := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font(theme, display)
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = color(theme, "ink", INK)
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.render_priority = 3
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.width = width / pixel
	l.add_to_group("paper_ink")
	return l


static func font(theme: Resource, display := true) -> Font:
	if theme != null and theme.has_method("font"): return theme.call("font", display)
	return FONT_DISPLAY if display else FONT_BODY


## Shrinks a label until it fits a width in metres.
static func fit(l: Label3D, max_size: int, max_width: float, min_size := 20) -> void:
	var f := l.font if l.font != null else ThemeDB.fallback_font
	var s := max_size
	while s > min_size and f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, -1, s).x * l.pixel_size > max_width: s -= 2
	l.font_size = s


static func humanize(key: String) -> String:
	var words: Array[String] = []
	for w in key.replace("-", "_").replace(" ", "_").split("_", false): words.append(w.capitalize())
	return " ".join(words)


## Fold a hinge up from the page: overshoot, settle, and a stepped wobble that reads as stop-motion.
static func fold_up(node: Node3D, hinge: Node3D, delay := 0.0, duration := 0.42) -> Tween:
	hinge.rotation.x = -PI * 0.5
	var tween := node.create_tween()
	if delay > 0.0: tween.tween_interval(delay)
	tween.tween_property(hinge, "rotation:x", 0.16, duration * 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(hinge, "rotation:x", -0.06, duration * 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(hinge, "rotation:x", 0.0, duration * 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	return tween


static func fold_down(node: Node3D, hinge: Node3D, duration := 0.28, target := -PI * 0.5) -> Tween:
	var tween := node.create_tween()
	tween.tween_property(hinge, "rotation:x", target, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return tween
