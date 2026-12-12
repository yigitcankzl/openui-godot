extends RefCounted

## Shared builders for the paper theme: cutout sheets on hinges, lettering, materials.
## Everything is created in code so a theme switch never touches a .tscn.

const DIR := "res://addons/openui_world/themes/paper/"
const CUTOUT_SHADER := preload("res://addons/openui_world/themes/paper/shaders/paper_cutout.gdshader")
const GRAIN := preload("res://addons/openui_world/themes/paper/textures/paper_grain.png")
const GRAIN_NORMAL := preload("res://addons/openui_world/themes/paper/textures/paper_normal.png")
const FONT_DISPLAY := preload("res://addons/openui_world/themes/paper/fonts/DMSerifDisplay-Regular.ttf")
const FONT_ITALIC := preload("res://addons/openui_world/themes/paper/fonts/DMSerifDisplay-Italic.ttf")
const FONT_BODY := preload("res://addons/openui_world/themes/paper/fonts/Karla.ttf")
const PAPERCRAFT_SHADER := preload("res://addons/openui_world/themes/paper/shaders/papercraft.gdshader")
const OUTLINE_SHADER := preload("res://addons/openui_world/themes/paper/shaders/ink_outline.gdshader")
const FIBRE := preload("res://addons/openui_world/themes/paper/textures/paper_fibre.jpg")
## The KayKit skeletons' gear, the same pieces the dungeon miniatures carry (parts/enemy.gd).
const GEAR := [["handslot.r", "res://assets/kaykit_skeletons/Skeleton_Blade.gltf"], ["handslot.l", "res://assets/kaykit_skeletons/Skeleton_Shield_Small_A.gltf"]]
const IDLE_NAMES := ["Idle_Combat", "Idle", "2H_Melee_Idle", "Unarmed_Idle"]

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
## One gentle unfold: up from the page with a small settle, about a third of a second.
static func fold_up(node: Node3D, hinge: Node3D, delay := 0.0, duration := 0.32) -> Tween:
	hinge.rotation.x = -PI * 0.5
	var tween := node.create_tween()
	if delay > 0.0: tween.tween_interval(delay)
	tween.tween_property(hinge, "rotation:x", 0.06, duration * 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(hinge, "rotation:x", 0.0, duration * 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tween


static func fold_down(node: Node3D, hinge: Node3D, duration := 0.28, target := -PI * 0.5) -> Tween:
	var tween := node.create_tween()
	tween.tween_property(hinge, "rotation:x", target, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return tween


# ------------------------------------------------------------------ papercraft models

## A stock 3D model (the same scene the dungeon draws) rebuilt as a folded card model: every
## surface gets the papercraft material (its own colours as card stock, flat folds, paper grain)
## with an ink outline pass; lights inside the model go, casting shadows stays. Returns the
## materials so the caller can fade or flash them (uniforms: fade, flash, tint).
static func papercraft(model: Node, theme: Resource = null) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	var cache := {}
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	outline.set_shader_parameter("ink", color(theme, "ink", INK))
	out.append(outline)
	for light in model.find_children("*", "Light3D", true, false):
		light.get_parent().remove_child(light)
		light.queue_free()
	for particles in model.find_children("*", "GPUParticles3D", true, false) + model.find_children("*", "CPUParticles3D", true, false):
		(particles as Node3D).visible = false
	var meshes: Array = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D: meshes.append(model)
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi.mesh == null: continue
		var sources: Array[Material] = []
		for s in mi.mesh.get_surface_count(): sources.append(mi.get_active_material(s))
		# a material_override would win over the per-surface papercraft materials
		mi.material_override = null
		for s in mi.mesh.get_surface_count():
			var src := sources[s]
			var mat: ShaderMaterial = cache.get(src)
			if mat == null:
				mat = ShaderMaterial.new()
				mat.shader = PAPERCRAFT_SHADER
				mat.set_shader_parameter("grain", FIBRE)
				mat.set_shader_parameter("paper_color", color(theme, "surface", PAPER))
				if src is BaseMaterial3D:
					var base := src as BaseMaterial3D
					mat.set_shader_parameter("source_texture", base.albedo_texture)
					var c := base.albedo_color
					mat.set_shader_parameter("source_tint", Color(c.r, c.g, c.b, 1.0))
					if base.emission_enabled:
						mat.set_shader_parameter("glow", base.emission * minf(base.emission_energy_multiplier, 2.0) * 0.35)
				elif src is ShaderMaterial:
					# water and portal shaders: blue-grey card
					mat.set_shader_parameter("source_tint", Color("6f97b4"))
				mat.next_pass = outline
				cache[src] = mat
				out.append(mat)
			mi.set_surface_override_material(s, mat)
	return out


## Equip a KayKit skeleton with its blade and shield and loop its idle clip from `phase` seconds,
## so two figures of the same kind do not move in step. Returns the AnimationPlayer (or null).
static func pose_figure(model: Node, phase := 0.0) -> AnimationPlayer:
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		var skeleton := skeletons[0] as Skeleton3D
		for entry in GEAR:
			if skeleton.find_bone(entry[0]) < 0 or not ResourceLoader.exists(entry[1]): continue
			var attach := BoneAttachment3D.new()
			attach.bone_name = entry[0]
			skeleton.add_child(attach)
			attach.add_child((load(entry[1]) as PackedScene).instantiate())
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty(): return null
	var player := players[0] as AnimationPlayer
	for idle in IDLE_NAMES:
		if not player.has_animation(idle): continue
		var clip := player.get_animation(idle)
		clip.loop_mode = Animation.LOOP_LINEAR
		player.play(idle)
		player.seek(fmod(phase, maxf(clip.length, 0.01)), true)
		break
	return player


## Height above its origin of everything a model draws, in its own units, before it enters the tree.
static func model_height(model: Node3D) -> float:
	return maxf(model_box(model).end.y, 0.0)


## Bounds of everything a model draws, in its own units (stray huge meshes, a glow plane, skipped).
static func model_box(model: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null: continue
		var xform := Transform3D.IDENTITY
		var walk: Node = mi
		while walk != null and walk != model:
			if walk is Node3D: xform = (walk as Node3D).transform * xform
			walk = walk.get_parent()
		var box := mi.mesh.get_aabb()
		if box.size.length() > 12.0: continue
		box = xform * box
		out = box if first else out.merge(box)
		first = false
	return out
