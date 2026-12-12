@tool
extends Node3D

## Scenery: a piece of the place the story happens in. `Prop(key, label?, anchor?)`.
## The key is a short registered vocabulary word (bridge, tree, tower, campfire, ...); the theme
## decides what it looks like through part_visuals.Prop. A prop never acts: it has no action, no
## prompt and no outcome, it only sets the scene. The host lays props out on its `scenery` anchor
## behind and around the action (see OpenUISceneryLayout); the model never writes coordinates.
##
## Visual lookup, in order: the active theme's part_visuals.Prop[key] when it is a PackedScene;
## the theme named by part_fallbacks.Prop (a data-only theme can borrow another theme's scenery,
## recoloured with part_styles.Prop.tint); the dungeon scenery. A key nobody draws becomes an
## honest lettered marker ("unknown prop"), never another object. Skin themes (paper, sci-fi)
## hide this geometry and draw their own from the same key.

const KEYS: Array[String] = ["bridge", "tree", "pine", "rock", "tower", "gate", "wall_ruin", "house", "tent", "campfire",
	"statue", "well", "crystal", "portal", "cart", "barrel", "crate", "banner", "signpost", "river"]
## Size of each key in part units (a skeleton miniature stands about 1.1 tall): h = height,
## r = footprint radius, kind = how the layout treats it (span: long and low, flat: lies on the
## table, tall/mid/low: stands in a slot; tall pieces get the slots furthest back).
const SHAPES := {
	"bridge": {"h": 0.75, "r": 1.25, "kind": "span", "length": 2.6, "width": 0.8},
	"tree": {"h": 1.9, "r": 0.5, "kind": "tall"},
	"pine": {"h": 2.0, "r": 0.5, "kind": "tall"},
	"rock": {"h": 0.55, "r": 0.45, "kind": "low"},
	"tower": {"h": 2.4, "r": 0.6, "kind": "tall"},
	"gate": {"h": 1.7, "r": 0.85, "kind": "tall"},
	"wall_ruin": {"h": 1.3, "r": 0.8, "kind": "tall"},
	"house": {"h": 1.7, "r": 0.85, "kind": "tall"},
	"tent": {"h": 1.05, "r": 0.6, "kind": "mid"},
	"campfire": {"h": 0.5, "r": 0.4, "kind": "low"},
	"statue": {"h": 1.55, "r": 0.4, "kind": "tall"},
	"well": {"h": 1.2, "r": 0.5, "kind": "mid"},
	"crystal": {"h": 0.95, "r": 0.4, "kind": "mid"},
	"portal": {"h": 1.8, "r": 0.8, "kind": "tall"},
	"cart": {"h": 0.85, "r": 0.6, "kind": "mid"},
	"barrel": {"h": 0.6, "r": 0.3, "kind": "low"},
	"crate": {"h": 0.7, "r": 0.4, "kind": "low"},
	"banner": {"h": 1.6, "r": 0.35, "kind": "tall"},
	"signpost": {"h": 1.2, "r": 0.35, "kind": "mid"},
	"river": {"h": 0.0, "r": 0.4, "kind": "flat", "length": 5.6, "width": 0.7},
}
const UNKNOWN_SHAPE := {"h": 1.0, "r": 0.4, "kind": "mid"}
const DEFAULT_THEME := "res://addons/openui_world/themes/dungeon/theme.tres"
const THEME_DIR := "res://addons/openui_world/themes/%s/theme.tres"
## Seconds a piece takes to appear (fade in with a small settle).
const APPEAR_TIME := 0.32
const LABEL_DECLUTTER := preload("res://addons/openui_world/openui_label_declutter.gd")

@export_enum("bridge", "tree", "pine", "rock", "tower", "gate", "wall_ruin", "house", "tent", "campfire", "statue", "well", "crystal", "portal", "cart", "barrel", "crate", "banner", "signpost", "river") var key: String = "tree":
	set(value):
		key = value
		_editor_reconfigure()
@export var label: String = "":
	set(value):
		label = value
		_editor_reconfigure()

var asset_registry: RefCounted
var world_theme: OpenUIWorldTheme
var _props: Dictionary = {"key": "tree", "label": ""}
var _model := Node3D.new()
var _caption := Label3D.new()
var _hit := StaticBody3D.new()
var _hit_shape := CollisionShape3D.new()
var _built_identity := ""
var _unknown := false
var _focused := false
var _ready_done := false
var _syncing_exports := false
var _flicker: Array[OmniLight3D] = []
var _flicker_base: Array[float] = []
var _outline: StandardMaterial3D

static var _default_theme: OpenUIWorldTheme


func _ready() -> void:
	_model.name = "Model"
	add_child(_model)
	_caption.name = "Caption"
	add_child(_caption)
	LABEL_DECLUTTER.register(_caption, "both", 1)
	_hit.name = "Hit"
	_hit.collision_layer = 8
	_hit.collision_mask = 0
	_hit.set_meta("openui_part", self)
	_hit_shape.name = "Shape"
	_hit_shape.shape = BoxShape3D.new()
	_hit.add_child(_hit_shape)
	add_child(_hit)
	_style_caption()
	_ready_done = true
	configure(_props)


func _process(_delta: float) -> void:
	if _flicker.is_empty():
		set_process(false)
		return
	var t := Time.get_ticks_msec() / 1000.0
	for i in _flicker.size():
		var light := _flicker[i]
		if not is_instance_valid(light): continue
		light.light_energy = _flicker_base[i] * (0.82 + 0.12 * sin(t * 9.1 + i) + 0.08 * sin(t * 23.0 + i * 2.3))


# ------------------------------------------------------------------ part API

func configure(next: Dictionary) -> void:
	for k in next.keys(): _props[k] = next[k]
	_sync_exports_from_props()
	if not _ready_done: return
	_build()
	_update_caption()
	_update_hit()


func set_asset_registry(registry: RefCounted) -> void:
	asset_registry = registry


func set_world_theme(next: OpenUIWorldTheme) -> void:
	world_theme = next
	if _ready_done:
		_build()
		_style_caption()
		_update_caption()


## The requested vocabulary key, normalised.
static var _CAMEL := RegEx.create_from_string("([a-z])([A-Z])")


func prop_key() -> String:
	return str(_props.get("key", "")).strip_edges().to_lower().replace(" ", "_").replace("-", "_")


func prop_label() -> String:
	return label_words(str(_props.get("label", "")))


## Models often copy CamelCase placeholders ("StoneBridge"); show them as words. Themes that
## draw their own place names use this too.
static func label_words(text: String) -> String:
	return _CAMEL.sub(text.strip_edges(), "$1 $2", true)


func is_unknown() -> bool:
	return _unknown


## Layout hints for OpenUISceneryLayout, in part units (scaled by the anchor like the part).
func prop_shape() -> Dictionary:
	return shape_of(prop_key())


static func shape_of(prop: String) -> Dictionary:
	return SHAPES.get(prop, UNKNOWN_SHAPE)


static func known_key(prop: String) -> bool:
	return SHAPES.has(prop)


func interaction_label() -> String:
	return ""


## Scenery has nothing to do when clicked; it only opens in the part inspector.
func activate() -> void:
	pass


func set_focused(on: bool) -> void:
	_focused = on
	if _outline == null:
		_outline = StandardMaterial3D.new()
		_outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_outline.albedo_color = Color("ffd66b")
		_outline.emission_enabled = true
		_outline.emission = Color("ffb52e")
		_outline.emission_energy_multiplier = 2.0
		_outline.cull_mode = BaseMaterial3D.CULL_FRONT
		_outline.grow = true
		_outline.grow_amount = 0.02
	for mesh in find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_overlay = _outline if on else null


## Scenery appears where it stands: one short fade with a small settle, no growing or dust, so
## the table stays calm while an answer streams in (a skin theme folds or projects its own pieces).
func appear() -> void:
	if not is_inside_tree() or Engine.is_editor_hint(): return
	_model.scale = Vector3.ONE * 0.94
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(_model, "scale", Vector3.ONE, APPEAR_TIME)
	fade_in(_model, APPEAR_TIME)
	_caption.modulate.a = 0.0
	create_tween().tween_property(_caption, "modulate:a", 1.0, 0.25).set_delay(0.12)


## Fades every mesh under `root` in from clear over `seconds` (GeometryInstance3D.transparency,
## which any material honours in Forward+ and Compatibility), then back to the opaque pass.
static func fade_in(root: Node, seconds: float) -> void:
	var meshes: Array[GeometryInstance3D] = []
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		if node is GeometryInstance3D and not node is Label3D and not node is GPUParticles3D and not node is CPUParticles3D: meshes.append(node as GeometryInstance3D)
	if meshes.is_empty() or not root.is_inside_tree(): return
	var set_clear := func(value: float) -> void:
		for mesh in meshes:
			if is_instance_valid(mesh): mesh.transparency = value
	set_clear.call(1.0)
	var tween := root.create_tween()
	tween.tween_method(set_clear, 1.0, 0.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func disappear() -> void:
	if Engine.is_editor_hint() or not is_inside_tree():
		queue_free()
		return
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_model, "scale", Vector3(1.0, 0.02, 1.0), 0.22)
	tween.parallel().tween_property(_caption, "modulate:a", 0.0, 0.15)
	tween.tween_callback(queue_free)


# ------------------------------------------------------------------ building

func _resolve() -> Dictionary:
	var prop := prop_key()
	var theme := world_theme
	if theme != null:
		var own := theme.visual("Prop", prop)
		if own is PackedScene: return {"scene": own, "theme": theme, "identity": "%s:%s" % [theme.id, prop]}
		var borrowed_id := str(theme.part_fallbacks.get("Prop", "")).strip_edges().to_lower()
		var borrowed := _theme_by_id(borrowed_id)
		if borrowed != null and borrowed != theme:
			var lent := borrowed.visual("Prop", prop)
			if lent is PackedScene: return {"scene": lent, "theme": borrowed, "identity": "%s<%s:%s" % [theme.id, borrowed.id, prop]}
	var fallback := _fallback_theme()
	if fallback != null:
		var base := fallback.visual("Prop", prop)
		if base is PackedScene: return {"scene": base, "theme": fallback, "identity": "default:%s" % prop}
	return {"scene": null, "identity": "unknown:%s:%s" % [theme.id if theme != null else "", prop]}


static func _theme_by_id(id: String) -> OpenUIWorldTheme:
	if id.is_empty() or not id.is_valid_identifier(): return null
	var path := THEME_DIR % id
	return load(path) as OpenUIWorldTheme if ResourceLoader.exists(path) else null


static func _fallback_theme() -> OpenUIWorldTheme:
	if _default_theme == null and ResourceLoader.exists(DEFAULT_THEME): _default_theme = load(DEFAULT_THEME) as OpenUIWorldTheme
	return _default_theme


func _build() -> void:
	var resolved := _resolve()
	var tint := _style("tint", null)
	var identity := "%s|%s|%s" % [resolved.identity, str(tint), prop_label() if resolved.scene == null else ""]
	if identity == _built_identity and _model.get_child_count() > 0: return
	_built_identity = identity
	for child in _model.get_children():
		_model.remove_child(child)
		child.queue_free()
	_flicker.clear()
	_flicker_base.clear()
	_model.rotation = Vector3.ZERO
	var packed := resolved.scene as PackedScene
	_unknown = packed == null
	if packed == null:
		_build_unknown()
	else:
		var visual := packed.instantiate() as Node3D
		visual.name = "Scenery"
		var extra: Variant = _style("scale_" + prop_key(), null)
		if extra != null: visual.scale *= float(extra)
		_model.add_child(visual)
		if tint is Color: _apply_tint(visual, tint as Color)
		for light in visual.find_children("*", "OmniLight3D", true, false):
			if light.has_meta("openui_flicker"):
				_flicker.append(light as OmniLight3D)
				_flicker_base.append((light as OmniLight3D).light_energy)
	set_process(not _flicker.is_empty() and not Engine.is_editor_hint())
	if _focused: set_focused(true)


func _style(name: String, fallback: Variant) -> Variant:
	return world_theme.style("Prop", name, fallback) if world_theme != null else fallback


func _theme_color(name: String, fallback: Color) -> Color:
	return world_theme.color(name, fallback) if world_theme != null else fallback


## A borrowed scenery set recoloured for this theme: every surface keeps its paint, multiplied.
func _apply_tint(root: Node, tint: Color) -> void:
	for mesh_node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := mesh_node as MeshInstance3D
		if mesh.mesh == null: continue
		if mesh.material_override != null:
			if mesh.material_override is StandardMaterial3D: mesh.material_override = _tinted(mesh.material_override as StandardMaterial3D, tint)
			continue
		for i in mesh.mesh.get_surface_count():
			var active := mesh.get_active_material(i) as StandardMaterial3D
			if active == null: continue
			mesh.set_surface_override_material(i, _tinted(active, tint))


func _tinted(source: StandardMaterial3D, tint: Color) -> StandardMaterial3D:
	var tinted := source.duplicate() as StandardMaterial3D
	tinted.albedo_color = source.albedo_color * tint
	if tinted.emission_enabled: tinted.emission = source.emission * tint.lightened(0.3)
	return tinted


## Honest fallback for a key no theme draws: a lettered marker on a small base, never a
## stand-in object. It names what was asked for so a reader sees the gap.
func _build_unknown() -> void:
	var card_color: Color = _style("marker_card", world_theme.style("Enemy", "standee_card", _theme_color("ink", Color("d9cbb0"))) if world_theme != null else Color("d9cbb0"))
	var ink := _theme_color("bg", Color("14100d"))
	var accent := _theme_color("accent", Color("d79a3d"))
	var holder := Node3D.new()
	holder.name = "UnknownProp"
	_model.add_child(holder)
	var base := MeshInstance3D.new()
	base.name = "Base"
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.34
	base_mesh.bottom_radius = 0.37
	base_mesh.height = 0.06
	base_mesh.radial_segments = 24
	base.mesh = base_mesh
	base.position.y = 0.03
	base.material_override = _flat_material(_theme_color("bg", Color("2a2420")).lightened(0.12), 0.8)
	holder.add_child(base)
	var post := MeshInstance3D.new()
	post.name = "Stake"
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.05, 0.5, 0.05)
	post.mesh = post_mesh
	post.position = Vector3(0, 0.3, -0.02)
	post.material_override = _flat_material(card_color.darkened(0.5), 0.8)
	holder.add_child(post)
	var card := MeshInstance3D.new()
	card.name = "Card"
	var card_mesh := BoxMesh.new()
	card_mesh.size = Vector3(0.72, 0.46, 0.025)
	card.mesh = card_mesh
	card.position = Vector3(0, 0.66, 0.0)
	card.rotation.x = deg_to_rad(-8.0)
	card.material_override = _flat_material(card_color, 0.9)
	holder.add_child(card)
	var stripe := MeshInstance3D.new()
	stripe.name = "Stripe"
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(0.72, 0.05, 0.03)
	stripe.mesh = stripe_mesh
	stripe.position = Vector3(0, 0.865, 0.0)
	stripe.rotation.x = card.rotation.x
	stripe.material_override = _flat_material(accent, 0.6)
	holder.add_child(stripe)
	var title := Label3D.new()
	title.name = "Lettering"
	var shown := prop_label() if not prop_label().is_empty() else _humanize(prop_key() if not prop_key().is_empty() else "unknown")
	title.text = shown
	title.font = world_theme.font(true) if world_theme != null else ThemeDB.fallback_font
	title.font_size = 72
	title.pixel_size = 0.0016
	title.modulate = ink
	title.outline_size = 0
	title.shaded = true
	title.position = Vector3(0, 0.69, 0.02)
	title.rotation.x = card.rotation.x
	title.set_meta("openui_theme_skip", true)
	holder.add_child(title)
	_fit(title, 72, 0.64)
	var note := Label3D.new()
	note.name = "Note"
	note.text = "unknown prop \"%s\"" % prop_key()
	note.font = world_theme.font(false) if world_theme != null else ThemeDB.fallback_font
	note.font_size = 30
	note.pixel_size = 0.0016
	note.modulate = Color(ink, 0.8)
	note.outline_size = 0
	note.shaded = true
	note.position = Vector3(0, 0.53, 0.035)
	note.rotation.x = card.rotation.x
	note.set_meta("openui_theme_skip", true)
	holder.add_child(note)
	_fit(note, 30, 0.66)


func _flat_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


static func _humanize(text: String) -> String:
	var words: Array[String] = []
	for w in text.replace("-", "_").replace(" ", "_").split("_", false): words.append(w.capitalize())
	return " ".join(words)


static func _fit(l: Label3D, max_size: int, max_width: float) -> void:
	var font := l.font if l.font != null else ThemeDB.fallback_font
	var size := max_size
	while size > 18 and font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * l.pixel_size > max_width: size -= 2
	l.font_size = size


func _style_caption() -> void:
	_caption.pixel_size = 0.0044
	_caption.font_size = 58
	_caption.outline_size = 16
	_caption.shaded = false
	_caption.double_sided = false
	_caption.render_priority = 2
	# drawn in the opaque pass, so a theme's depth of field reads the caption's own depth and
	# keeps it sharp instead of blurring it with the far wall behind
	_caption.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	_caption.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_caption.set_meta("openui_font_role", "display")
	_caption.set_meta("openui_theme_keep_color", true)
	_caption.font = world_theme.font(true) if world_theme != null else ThemeDB.fallback_font
	_caption.modulate = Color(_theme_color("ink", Color("f2e9d4")), _caption.modulate.a)
	_caption.outline_modulate = Color(_theme_color("bg", Color("10151b")), 0.9)


## A label floats just above the piece, like a place name on a map, and always faces the reader.
func _update_caption() -> void:
	var text := prop_label()
	_caption.text = text
	_caption.visible = not text.is_empty() and not _unknown
	var shape := prop_shape()
	_caption.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	# over the drawn piece's real top, so a flag or a spire never runs through the name
	_caption.position = Vector3(0, maxf(maxf(float(shape.get("h", 1.0)), _model_top()), 0.3) + 0.18, 0)
	_caption.rotation = Vector3.ZERO
	_fit(_caption, 58, maxf(2.2, float(shape.get("r", 0.4)) * 4.0))


## Height of the drawn scenery above the part's base (0 when nothing is drawn yet), measured
## at the model's rest scale so a piece still growing out of the table reads its full height.
func _model_top() -> float:
	if not _model.is_inside_tree(): return 0.0
	var top := 0.0
	var to_model := _model.global_transform.affine_inverse()
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or not mesh.visible: continue
		var box := mesh.get_aabb()
		if box.size.length() > 12.0: continue
		var local := to_model * mesh.global_transform
		for i in 8: top = maxf(top, (local * box.get_endpoint(i)).y)
	return top


func _update_hit() -> void:
	var shape := prop_shape()
	var box := _hit_shape.shape as BoxShape3D
	var kind := str(shape.get("kind", ""))
	if kind == "span": box.size = Vector3(float(shape.length), maxf(float(shape.h), 0.2), float(shape.width))
	elif kind == "flat": box.size = Vector3(float(shape.length) * 0.6, 0.05, float(shape.width))
	else:
		var r := float(shape.get("r", 0.4))
		box.size = Vector3(r * 1.6, maxf(float(shape.get("h", 1.0)), 0.2), r * 1.6)
	_hit_shape.position.y = box.size.y * 0.5


func _dust() -> void:
	var shape := prop_shape()
	var r := float(shape.get("r", 0.4))
	for i in 7:
		var mote := MeshInstance3D.new()
		mote.name = "Dust"
		var sphere := SphereMesh.new()
		sphere.radius = 0.035
		sphere.height = 0.07
		sphere.radial_segments = 6
		sphere.rings = 3
		mote.mesh = sphere
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.62, 0.53, 0.42, 0.6)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mote.material_override = material
		mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var angle := float(i) / 7.0 * TAU
		mote.position = Vector3(cos(angle) * r * 0.7, 0.03, sin(angle) * r * 0.7)
		add_child(mote)
		var tween := create_tween().set_parallel(true)
		tween.tween_property(mote, "position", mote.position * 1.7 + Vector3(0, 0.12, 0), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(mote, "scale", Vector3.ONE * 0.1, 0.45)
		tween.chain().tween_callback(mote.queue_free)


# ------------------------------------------------------------------ editor exports

func _editor_reconfigure() -> void:
	if not Engine.is_editor_hint() or _syncing_exports: return
	configure(_props_from_exports())


func _sync_exports_from_props() -> void:
	_syncing_exports = true
	key = str(_props.get("key", key))
	label = str(_props.get("label", label)) if _props.get("label", label) != null else ""
	_syncing_exports = false


func _props_from_exports() -> Dictionary:
	return {"key": key, "label": label}
