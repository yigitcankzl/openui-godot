extends Node3D

## The sci-fi look of one generated part. The sci-fi theme adds this as a child of the part:
## it hides the part's own meshes and lights (render layers only, so collisions, focus,
## animations and program state stay exactly as they were), builds a holo-table version of
## the same props, and projects it in (a scan line climbing the hologram) when the part's
## statement completes. Leaving the theme (release_node) scans it back out and restores the part.
##
## Colour grammar: cyan = the table's own data, ice white = lettering, amber = hostile or
## warning. Solid models are reserved for things you can pick up (wares, credits, the die).

const KIT := preload("res://addons/openui_world/themes/scifi/scifi_kit.gd")
const PROP := preload("res://addons/openui_world/parts/prop.gd")
const MODELS := preload("res://addons/openui_world/themes/scifi/scifi_models.gd")
const HIDDEN_META := "scifi_hidden_layers"
const HIDDEN_LIGHT_META := "scifi_hidden_cull"
const GROUP := "scifi_skin"
const CHANNEL_SHADER := preload("res://addons/openui_world/themes/scifi/shaders/channel.gdshader")
const SHAPES_KNOWN := ["river"]  # flat scenery the skin draws itself (no baked mesh)
## Shared with the other skins: a die visual's own transform before a theme scaled it.
const DIE_BASE_META := "openui_die_base"
const DIE_SCALE := 1.75
## The KayKit skeletons' gear and idle clips, as the dungeon miniatures carry them (parts/enemy.gd).
const GEAR := [["handslot.r", "res://assets/kaykit_skeletons/Skeleton_Blade.gltf"], ["handslot.l", "res://assets/kaykit_skeletons/Skeleton_Shield_Small_A.gltf"]]
const IDLE_NAMES := ["Idle_Combat", "Idle", "2H_Melee_Idle", "Unarmed_Idle"]
## A stock model draws at the dungeon miniature's scale (parts/enemy.gd MODEL_SCALE).
const FIGURE_SCALE := 0.46

var part: Node3D
var theme: Resource
var kind := ""
var statement_id := ""

var _root := Node3D.new()
var _signature := ""
var _leaving := false
var _finished := false
var _projected := false
var _scan_clock := 0.0
var _view: Node
var _focused := false
var _external: Array[Node] = []

## Everything that projects in: {"mat": ShaderMaterial, "labels": Array, "panel": bool}
var _reveals: Array[Dictionary] = []
var _solids: Array[Node3D] = []
var _beams: Array[MeshInstance3D] = []

# enemy
var _hp := -1
var _dead := false
var _figure: Node3D
var _figure_mat: ShaderMaterial
## depth-only first pass of a real model's projection (KIT.holo_solid); follows _figure_mat
var _figure_depth: ShaderMaterial
## a rigged figure reveals in world height: its feet (holder) and height before the part scale
var _figure_world_height := 0.0
## per-surface projection passes of an untextured model (depth materials; their lit next_pass
## follows _figure_mat)
var _figure_surfaces: Array[ShaderMaterial] = []
var _figure_holder: Node3D
var _emitter_node: Node3D
var _plate_mat: ShaderMaterial
var _plate_title: Label3D
var _level_chip: ShaderMaterial
var _plate_status: Label3D
var _hp_label: Label3D
var _segments: Array[MeshInstance3D] = []
var _segment_on: StandardMaterial3D
var _segment_off: StandardMaterial3D
var _reticle: Sprite3D
var _bob_phase := 0.0
var _yaw_offset := 0.0
# item / dice / card
var _ware: Node3D
var _roll_label: Label3D
var _last_roll := ""
var _card_mat: ShaderMaterial
var _pawn: Node3D


func setup(next_part: Node3D, next_theme: Resource) -> void:
	part = next_part
	theme = next_theme
	kind = str(part.get_meta("openui_type", ""))
	statement_id = str(part.get_meta("openui_statement_id", ""))
	name = "ScifiSkin"
	add_to_group(GROUP)
	# Another theme's apply_to_node() must not restyle the projection while it scans out.
	set_meta("openui_theme_skip", true)
	_root.name = "ScifiRoot"
	add_child(_root)
	_bob_phase = float(absi(hash(statement_id)) % 628) / 100.0
	_yaw_offset = deg_to_rad(float(absi(hash(statement_id + "yaw")) % 11) - 5.0)


func _ready() -> void:
	_view = _find_view()
	if _view != null and _view.has_signal("statement_completed"):
		_view.connect("statement_completed", _on_statement_completed)
	call_deferred("_initial_projection")


func refresh() -> void:
	if _leaving or part == null: return
	_hide_originals()
	var props: Dictionary = part.get_meta("openui_props", {})
	var signature := _signature_for(props)
	if signature != _signature:
		_signature = signature
		_rebuild(props)
	_update_live(props)


# ------------------------------------------------------------------ lifecycle

func _initial_projection() -> void:
	if _projected or _leaving: return
	# Theme switch or an already-written statement: project in a short cascade.
	var order := absi(hash(statement_id)) % 7
	_project_all(0.02 * order)


func _on_statement_completed(id: String) -> void:
	if id != statement_id or _leaving: return
	_project_all(0.0)


func _project_all(delay: float) -> void:
	_projected = true
	var i := 0
	for entry in _reveals:
		var mat: ShaderMaterial = entry.mat
		if bool(entry.get("panel", false)):
			KIT.print_in(self, mat, entry.get("labels", []), delay + 0.03 * i, 0.3)
		else:
			# one short flicker-on: the scan line climbs the figure in a third of a second
			KIT.materialize(self, mat, delay + 0.03 * i, 0.34)
			KIT.glitch(self, mat, 0.35, 0.3)
			for l in entry.get("labels", []):
				if is_instance_valid(l):
					(l as Label3D).modulate.a = 0.0
					create_tween().tween_property(l, "modulate:a", 1.0, 0.2).set_delay(delay + 0.2)
		i += 1
	for solid in _solids:
		if not is_instance_valid(solid): continue
		var target := solid.scale if solid.scale.length() > 0.01 else Vector3.ONE
		solid.scale = target * 0.85
		var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(solid, "scale", target, 0.3).set_delay(delay + 0.05)
	# the HP segments are lit quads, not part of the plate's shader: they light up once it has printed
	for seg in _segments:
		if not is_instance_valid(seg): continue
		seg.visible = false
		create_tween().tween_callback(seg.set_visible.bind(true)).set_delay(delay + 0.32)
	for b in _beams:
		if not is_instance_valid(b): continue
		var mat := b.material_override as ShaderMaterial
		var rest: float = mat.get_shader_parameter("strength")
		mat.set_shader_parameter("strength", rest * 2.0)
		create_tween().tween_property(mat, "shader_parameter/strength", rest, 0.4).set_delay(delay).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if part == null or not is_instance_valid(part): return
	if part.get_meta("openui_theme_applied", theme) != theme:
		release(false)
		return
	_sync_projection()
	if _leaving: return
	_scan_clock += delta
	if _scan_clock > 0.25:
		_scan_clock = 0.0
		_hide_originals()
	_update_focus()
	_follow(delta)


## Focus (crosshair or edit panel): a white targeting bracket locks on, the readout brightens.
func _update_focus() -> void:
	var focused := false
	var flag: Variant = part.get("_focused")
	if flag is bool: focused = flag
	if not focused and _edit_target() == part: focused = true
	for holder in [self] + _external:
		if not is_instance_valid(holder): continue
		for mesh in (holder as Node).find_children("*", "MeshInstance3D", true, false):
			var m := mesh as MeshInstance3D
			if m.material_overlay != null:
				focused = true
				m.material_overlay = null
	if focused == _focused: return
	_focused = focused
	if _reticle != null:
		_reticle.visible = true
		var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_reticle.scale = Vector3.ONE * (1.35 if focused else 1.0)
		tween.tween_property(_reticle, "scale", Vector3.ONE * (1.0 if focused else 1.25), 0.22)
		tween.tween_property(_reticle, "modulate:a", 1.0 if focused else 0.0, 0.16)
	if _plate_mat != null: _plate_mat.set_shader_parameter("glow", 2.6 if focused else 1.6)
	if _card_mat != null:
		_card_mat.set_shader_parameter("glow", 2.8 if focused else 1.6)
		_card_mat.set_shader_parameter("line", KIT.ice(theme) if focused else KIT.cyan(theme))
	if _figure_mat != null: _figure_mat.set_shader_parameter("intensity", float(_figure_mat.get_meta("rest_intensity", 1.0)) * (1.35 if focused else 1.0))


## Duck-typed: a host's part inspector (the adventure's `_edit_overlay.inspector`) open on this part.
func _edit_target() -> Node:
	if _view == null: return null
	var host := _view.get_parent()
	var overlay: Variant = host.get("_edit_overlay") if host != null else null
	if not overlay is Object or not is_instance_valid(overlay): return null
	var inspector: Variant = (overlay as Object).get("inspector")
	if not inspector is OpenUIPartInspector or not (inspector as OpenUIPartInspector).is_open(): return null
	var target: Variant = (inspector as OpenUIPartInspector).target
	return target as Node if target is Node and is_instance_valid(target) else null


## Leave the part (called through the theme's release_node()). Animated: the projection scans
## out first and the part's own look comes back when it is gone. Otherwise, or when called a
## second time, everything goes at once, so nothing holographic is left on a direct switch.
func release(animated := false) -> void:
	if _finished: return
	if _leaving or not animated or not is_inside_tree():
		_leaving = true
		_finish_release()
		return
	_leaving = true
	var tween := create_tween().set_parallel(true)
	for entry in _reveals:
		tween.tween_property(entry.mat, "shader_parameter/reveal", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(entry.mat, "shader_parameter/glitch", 0.6, 0.08)
	for solid in _solids:
		if is_instance_valid(solid): tween.tween_property(solid, "scale", Vector3.ONE * 0.001, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	for holder in [self] + _external:
		if not is_instance_valid(holder): continue
		for l in (holder as Node).find_children("*", "Label3D", true, false):
			tween.tween_property(l, "modulate:a", 0.0, 0.12)
	tween.chain().tween_callback(_finish_release)


func _finish_release() -> void:
	if _finished: return
	_finished = true
	_restore_originals()
	_free_external()
	if part != null and is_instance_valid(part):
		if part.has_meta("scifi_skin") and part.get_meta("scifi_skin") == self: part.remove_meta("scifi_skin")
	if get_parent() != null: get_parent().remove_child(self)
	queue_free()


func _exit_tree() -> void:
	if _leaving: _free_external()


func _free_external() -> void:
	for node in _external:
		if is_instance_valid(node):
			if node.get_parent() != null: node.get_parent().remove_child(node)
			node.queue_free()
	_external.clear()


## A piece that rides one of the part's own nodes (card holder, map marker, figurine, Say rig).
func _attach_external(holder: Node3D, host: Node3D) -> void:
	holder.add_to_group(GROUP)
	holder.set_meta("openui_theme_skip", true)
	if host == null:
		_root.add_child(holder)
		return
	host.add_child(holder)
	_external.append(holder)


# ------------------------------------------------------------------ hiding the part's own look

func _hide_originals() -> void:
	if part == null: return
	_hide_walk(part, true)


func _foreign_skin(node: Node) -> bool:
	return node == self or node.is_in_group(GROUP) or node.is_in_group("paper_skin")


func _hide_walk(node: Node, is_root: bool) -> void:
	if _foreign_skin(node): return
	if not is_root and node.has_meta("openui_managed"): return  # nested parts own their skins
	if kind == "Dice" and node is RigidBody3D:
		_style_die(node as RigidBody3D)
		return
	# Another theme's skin may have hidden this node first (a direct paper -> sci-fi switch);
	# its saved value, not the current zero, is the part's real look.
	if node is Light3D:
		var light := node as Light3D
		if not light.has_meta(HIDDEN_LIGHT_META):
			light.set_meta(HIDDEN_LIGHT_META, _foreign_saved(light, "_hidden_cull", light.light_cull_mask))
		light.light_cull_mask = 0
	elif node is VisualInstance3D:
		var visual := node as VisualInstance3D
		if not visual.has_meta(HIDDEN_META):
			visual.set_meta(HIDDEN_META, _foreign_saved(visual, "_hidden_layers", visual.layers))
		OpenUIWorldTheme.set_render_layers(visual, 0)
	for child in node.get_children(): _hide_walk(child, false)


const FOREIGN_PREFIXES := ["paper"]


func _foreign_saved(node: Node, suffix: String, current: Variant) -> Variant:
	for prefix in FOREIGN_PREFIXES:
		if node.has_meta(prefix + suffix): return node.get_meta(prefix + suffix)
	return current


## When another theme took over after this one, it saved this skin's zeroes as "original";
## hand it the real value instead of un-hiding the node under its skin.
func _hand_over(node: Node, suffix: String, original: Variant) -> bool:
	var handed := false
	for prefix in FOREIGN_PREFIXES:
		if node.has_meta(prefix + suffix):
			node.set_meta(prefix + suffix, original)
			handed = true
	return handed


func _restore_originals() -> void:
	if part == null or not is_instance_valid(part): return
	_restore_walk(part, true)


func _restore_walk(node: Node, is_root: bool) -> void:
	if _foreign_skin(node): return
	if not is_root and node.has_meta("openui_managed"): return
	if node.has_meta(HIDDEN_META):
		var original: Variant = node.get_meta(HIDDEN_META)
		if not _hand_over(node, "_hidden_layers", original): OpenUIWorldTheme.set_render_layers(node as VisualInstance3D, int(original))
		node.remove_meta(HIDDEN_META)
	if node.has_meta(HIDDEN_LIGHT_META):
		var original_mask: Variant = node.get_meta(HIDDEN_LIGHT_META)
		if not _hand_over(node, "_hidden_cull", original_mask): (node as Light3D).light_cull_mask = int(original_mask)
		node.remove_meta(HIDDEN_LIGHT_META)
	if node.has_meta("scifi_die_original"):
		var original_mat: Variant = node.get_meta("scifi_die_original")
		if not _hand_over(node, "_die_original", original_mat): (node as MeshInstance3D).material_override = original_mat
		node.remove_meta("scifi_die_original")
		node.remove_meta("scifi_die_material")
	if node is Label3D and node.has_meta("scifi_label_original"):
		var saved: Array = node.get_meta("scifi_label_original")
		if not _hand_over(node, "_label_original", saved[0]):
			(node as Label3D).modulate = saved[0]
		(node as Label3D).outline_modulate = saved[1]
		node.remove_meta("scifi_label_original")
	if node.has_meta(DIE_BASE_META):
		(node as Node3D).transform = node.get_meta(DIE_BASE_META)
		node.remove_meta(DIE_BASE_META)
	for child in node.get_children(): _restore_walk(child, false)


## The one physical object on the holo-table: a gunmetal die with lit numerals.
func _style_die(body: RigidBody3D) -> void:
	var first := true
	for child in body.get_children():
		if child is MeshInstance3D and first:
			first = false
			var mesh := child as MeshInstance3D
			if child.has_meta("scifi_die_material"):
				# re-apply if a theme that left after us put its saved material back
				if mesh.material_override != child.get_meta("scifi_die_material"): mesh.material_override = child.get_meta("scifi_die_material")
				continue
			child.set_meta("scifi_die_original", _foreign_saved(child, "_die_original", mesh.material_override))
			var mat := StandardMaterial3D.new()
			mat.albedo_color = _knob("body", Color("1c2438"))
			mat.metallic = 0.6
			mat.roughness = 0.32
			mat.metallic_specular = 0.8
			mat.rim_enabled = true
			mat.rim = 0.8
			mat.rim_tint = 0.2
			mesh.material_override = mat
			child.set_meta("scifi_die_material", mat)
		elif child is Label3D:
			var number := child as Label3D
			if not child.has_meta("scifi_label_original"):
				number.set_meta("scifi_label_original", [_foreign_saved(number, "_label_original", number.modulate), number.outline_modulate])
			number.modulate = _knob("numerals", KIT.cyan(theme)) * 1.6
			number.outline_modulate = Color(0, 0, 0, 0)


# ------------------------------------------------------------------ building

func _signature_for(props: Dictionary) -> String:
	match kind:
		"Enemy": return "%s|%s|%s|%s|%s" % [props.get("model", ""), props.get("name", ""), props.get("scale", 1.0), props.get("level", 0), props.get("tint", "")]
		"Item": return "%s|%s|%s|%s|%s|%s" % [props.get("model", ""), props.get("name", ""), props.get("price", 0), props.get("owned", false), props.get("rarity", ""), props.get("tint", "")]
		"MapTable": return JSON.stringify([props.get("nodes", []), props.get("paths", [])])
		"ChoiceCard": return "%s|%s|%s" % [props.get("label", ""), props.get("hint", ""), props.get("icon", "")]
		"Note": return "%s|%s|%s|%s" % [props.get("title", ""), props.get("body", ""), props.get("reward", ""), props.get("difficulty", "")]
		"PriceTag": return "%s|%s" % [props.get("text", ""), props.get("price", "")]
		"Say": return "%s|%s" % [props.get("speaker", ""), props.get("text", "")]
		"CoinPile": return str(mini(int(props.get("amount", 0)), 400) / 4)
		"Dice": return "%s|%s" % [props.get("sides", "d6"), props.get("count", 1)]
		"Prop": return "%s|%s" % [props.get("key", ""), props.get("label", "")]
	return ""


func _rebuild(props: Dictionary) -> void:
	for child in _root.get_children(): child.queue_free()
	_free_external()
	_reveals.clear()
	_solids.clear()
	_beams.clear()
	_figure = null
	_figure_mat = null
	_figure_depth = null
	_figure_world_height = 0.0
	_figure_surfaces.clear()
	_figure_holder = null
	_emitter_node = null
	_plate_mat = null
	_plate_title = null
	_level_chip = null
	_plate_status = null
	_hp_label = null
	_segments.clear()
	_reticle = null
	_ware = null
	_roll_label = null
	_last_roll = ""
	_card_mat = null
	_pawn = null
	match kind:
		"Enemy": _build_enemy(props)
		"Item": _build_item(props)
		"MapTable": _build_map(props)
		"ChoiceCard": _build_card(props)
		"Note": _build_note(props)
		"PriceTag": _build_tag(props, _root, Vector3(0, 0.0, 0), true)
		"Say": _build_say(props)
		"CoinPile": _build_coins(props)
		"Dice": _build_dice(props)
		"Prop": _build_prop(props)
	for entry in _reveals:
		(entry.mat as ShaderMaterial).set_shader_parameter("reveal", 1.0 if _projected else 0.0)
		if not _projected:
			for l in entry.get("labels", []):
				if is_instance_valid(l): (l as Label3D).modulate.a = 0.0


func _reveal(mat: ShaderMaterial, labels: Array = [], is_panel := true) -> void:
	_reveals.append({"mat": mat, "labels": labels, "panel": is_panel})


## A chamfered holo readout standing in its parent's XY plane, origin at its bottom centre.
func _panel(parent: Node3D, size: Vector2, tint: Color, options := {}) -> Dictionary:
	var holder := Node3D.new()
	parent.add_child(holder)
	var mat := KIT.panel(size, tint, options)
	var q := KIT.quad(size, mat)
	q.position = Vector3(0, size.y * 0.5, 0)
	holder.add_child(q)
	return {"holder": holder, "mat": mat, "quad": q, "size": size}


## A projector: hex lens on the table, a faint cone of light and a ring.
func _emitter(parent: Node3D, radius: float, tint: Color, beam_height := 0.0) -> Node3D:
	var base := Node3D.new()
	base.name = "Emitter"
	parent.add_child(base)
	var plate := KIT.mesh_node(KIT.cached("emit_plate", func() -> ArrayMesh: return KIT.merge([[KIT.cyl(1.0, 1.08, 0.03, 6), KIT.xf(Vector3(0, 0.015, 0))]])), KIT.solid(KIT.color(theme, "outline", KIT.STEEL).darkened(0.35), 0.4, 0.4))
	plate.scale = Vector3(radius, 1.0, radius)
	base.add_child(plate)
	var ring := KIT.mesh_node(KIT.cached("emit_ring", func() -> ArrayMesh: return KIT.merge([[KIT.ring(0.86, 0.92, 6, 3), KIT.xf(Vector3(0, 0.032, 0))]])), KIT.emissive(tint, 1.8))
	ring.scale = Vector3(radius, 1.0, radius)
	base.add_child(ring)
	var lens := KIT.mesh_node(KIT.cached("emit_lens", func() -> ArrayMesh: return KIT.merge([[KIT.cyl(0.3, 0.34, 0.02, 6), KIT.xf(Vector3(0, 0.035, 0))]])), KIT.emissive(tint, 1.4))
	lens.scale = Vector3(radius, 1.0, radius)
	base.add_child(lens)
	if beam_height > 0.0:
		var cone := MeshInstance3D.new()
		cone.mesh = KIT.cyl(radius * 1.05, radius * 0.3, beam_height, 12)
		var mat := KIT.beam(tint, 0.12)
		mat.set_shader_parameter("height", beam_height)
		cone.material_override = mat
		cone.position.y = beam_height * 0.5 + 0.03
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		base.add_child(cone)
		_beams.append(cone)
	return base


func _hostile() -> Color:
	return KIT.amber(theme)


func _build_enemy(props: Dictionary) -> void:
	var model := str(props.get("model", "")).strip_edges().to_lower()
	var figure_id := str(MODELS.FIGURES.get(model, ""))
	var scale_value := clampf(float(props.get("scale", 1.0)), 0.4, 2.2) * float(_knob("height", 1.0))
	var hostile := _hostile()
	var projection := _tint(hostile)
	_figure_holder = Node3D.new()
	_figure_holder.name = "Projection"
	_root.add_child(_figure_holder)
	var height := 0.9 * scale_value
	var scene := _visual("Enemy", model) as PackedScene
	if scene != null:
		var figure := scene.instantiate() as Node3D
		# a stock model (the dungeon's own skeleton) projects at the miniature's scale, armed and idling
		var stock := not figure.has_meta("height")
		var stock_scale := FIGURE_SCALE * float(_knob("model_scale", 1.0))
		if stock: _equip(figure)
		# in the model's own units: the reveal span is scaled by the figure's transform
		var natural := maxf(_model_height(figure) if stock else float(figure.get_meta("height", 1.0)), 0.3)
		if stock: figure.scale = Vector3.ONE * stock_scale
		# each kind projects in its own shade of the hostile colour, unless the program tints it
		if str(props.get("tint", "")).strip_edges().is_empty():
			if (figure.get_meta("projection") if figure.has_meta("projection") else null) is Color: projection = figure.get_meta("projection")
			elif _knob("projection", null) is Color: projection = _knob("projection", null)
		height = natural * scale_value * (stock_scale if stock else 1.0)
		_emitter_node = _emitter(_root, 0.26 * clampf(scale_value, 0.7, 1.4), projection, height * 0.9)
		_figure_mat = KIT.holo(projection, float(_knob("intensity", 0.5)), float(_knob("body", 0.2)))
		_figure_mat.set_shader_parameter("scan_density", 46.0)
		_figure_mat.set_shader_parameter("scan_strength", float(_knob("scan_strength", 0.1)))
		_figure_mat.set_shader_parameter("fresnel_power", 1.8)
		_figure_depth = KIT.holo_solid(_figure_mat, true)
		_figure_world_height = natural * 1.04
		KIT.holo_detail(_figure_mat, figure)
		_project_figure(figure)
		figure.name = "Figure"
		figure.scale = (figure.scale if stock else Vector3.ONE) * scale_value
		# a stock figure leans back a touch toward the high camera so its face reads under a hood
		if stock: figure.rotation.x = deg_to_rad(float(_knob("model_lean", -10.0)))
		figure.position.y = 0.05
		_figure_holder.add_child(figure)
		_figure = figure
		_loop_idle(figure)
		_reveal(_figure_mat, [], false)
	else:
		_emitter_node = _emitter(_root, 0.26, projection, 0.0)
		_unknown_standee(model, height, projection)
	_reticle = _make_reticle(Vector3(0, height * 0.55, 0), Vector2(maxf(0.5, height * 0.6), height * 0.9))
	_figure_holder.add_child(_reticle)
	# name plate: who, what, how much is left
	var plate_w := float(_knob("plate_width", 0.64))
	var level := int(props.get("level", 0))
	var plate := _panel(_root, Vector2(plate_w, 0.25), hostile, {"header": 0.0, "chamfer": 0.035, "tick_length": 0.06, "fill": Color(0.03, 0.04, 0.07, 0.86)})
	var holder: Node3D = plate.holder
	holder.position = Vector3(0, 0.0, 0.42)
	holder.rotation.x = -0.42
	# plates of figures standing side by side slide apart instead of printing over each other
	PROP.LABEL_DECLUTTER.register(holder, "side", 0)
	_plate_mat = plate.mat
	_plate_title = KIT.label(str(props.get("name", "Hostile")).to_upper(), 60, 0.0015, KIT.font(theme, true), KIT.ice(theme))
	_plate_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	KIT.fit(_plate_title, 60, plate_w - 0.06 - (0.11 if level > 0 else 0.0), 30)
	var plate_labels: Array = []
	if level > 0:
		# threat level: a small amber chip notched into the plate's top-right corner
		var chip := _panel(holder, Vector2(0.1, 0.052), hostile, {"chamfer": 0.014, "tick_length": 0.0, "fill": Color(hostile, 0.22), "priority": 2})
		(chip.holder as Node3D).position = Vector3(plate_w * 0.5 - 0.075, 0.172, 0.001)
		var lv := KIT.label("LV %d" % level, 30, 0.0012, KIT.font(theme, true), KIT.ice(theme))
		lv.position = Vector3(0, 0.027, 0.002)
		(chip.holder as Node3D).add_child(lv)
		plate_labels.append(lv)
		_reveal(chip.mat, [])
		_level_chip = chip.mat
	_plate_title.position = Vector3(-plate_w * 0.5 + 0.03, 0.19, 0.002)
	holder.add_child(_plate_title)
	var cls := "HOSTILE · " + (str(MODELS.CLASS_NAMES.get(figure_id, "CONTACT")) if scene != null else "UNVERIFIED")
	_plate_status = KIT.label(cls, 30, 0.0013, KIT.font(theme, false), hostile)
	_plate_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_plate_status.position = Vector3(-plate_w * 0.5 + 0.03, 0.127, 0.002)
	holder.add_child(_plate_status)
	_hp_label = KIT.label("", 34, 0.0013, KIT.font(theme, false), KIT.ice(theme))
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hp_label.position = Vector3(plate_w * 0.5 - 0.03, 0.056, 0.002)
	holder.add_child(_hp_label)
	var max_hp := maxi(1, int(props.get("max_hp", props.get("hp", 1))))
	var count := clampi(max_hp, 4, 20)
	var bar_w := plate_w - 0.24
	var gap := 0.006
	var seg_w := (bar_w - gap * (count - 1)) / count
	_segment_on = KIT.emissive(hostile, 2.0)
	_segment_off = KIT.solid(KIT.color(theme, "outline", KIT.STEEL), 0.8)
	for i in count:
		var seg := KIT.quad(Vector2(seg_w, 0.028), _segment_off)
		seg.position = Vector3(-plate_w * 0.5 + 0.03 + seg_w * 0.5 + i * (seg_w + gap), 0.056, 0.003)
		holder.add_child(seg)
		_segments.append(seg)
	_reveal(plate.mat, [_plate_title, _plate_status, _hp_label] + plate_labels)
	_hp = -1


## A rigged figure keeps breathing on the glass: its idle clip (the scene's "idle" meta) loops,
## started at a per-part offset so two of the same kind do not move in step.
func _loop_idle(figure: Node3D) -> void:
	var player := figure.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var idle := str(figure.get_meta("idle", ""))
	if idle.is_empty() and player != null:
		for candidate in IDLE_NAMES:
			if player.has_animation(candidate):
				idle = candidate
				break
	if player == null or idle.is_empty() or not player.has_animation(idle): return
	var clip := player.get_animation(idle)
	clip.loop_mode = Animation.LOOP_LINEAR
	player.play(idle)
	player.seek(fmod(_bob_phase, maxf(clip.length, 0.01)), true)


## Projects a rigged figure. A textured surface samples its maps (KIT.holo_detail); a flat-colour
## surface gets its own pass shaded by its colour's lightness, so eyes, visors and trim still
## read apart from the body.
func _project_figure(figure: Node3D) -> void:
	for node in figure.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null: continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sources: Array[Material] = []
		for s in mi.mesh.get_surface_count(): sources.append(mi.get_active_material(s))
		# a material_override would win over the per-surface projection passes
		mi.material_override = null
		for s in mi.mesh.get_surface_count():
			var src := sources[s] as BaseMaterial3D
			if src == null or src.albedo_texture == _figure_mat.get_shader_parameter("detail_albedo"):
				mi.set_surface_override_material(s, _figure_depth)
				continue
			if src.albedo_texture != null:
				# a second texture atlas in the same model (scenery mixes packs): its own lit pass
				var textured := _figure_mat.duplicate() as ShaderMaterial
				textured.set_shader_parameter("detail_albedo", src.albedo_texture)
				var textured_depth := _figure_depth.duplicate() as ShaderMaterial
				textured_depth.next_pass = textured
				mi.set_surface_override_material(s, textured_depth)
				_figure_surfaces.append(textured_depth)
				continue
			var lit := _figure_mat.duplicate() as ShaderMaterial
			var c := src.albedo_color
			lit.set_shader_parameter("surface_lum", c.r * 0.3 + c.g * 0.59 + c.b * 0.11)
			# eyes, lenses and lamps burn white-hot so a face reads from the high camera
			if src.emission_enabled or src.resource_name.to_lower().contains("eye"):
				lit.set_shader_parameter("surface_glow", 1.0)
			var depth := _figure_depth.duplicate() as ShaderMaterial
			depth.next_pass = lit
			mi.set_surface_override_material(s, depth)
			_figure_surfaces.append(depth)


const FIGURE_SYNCED := ["reveal", "reveal_bottom", "reveal_top", "glitch", "intensity", "dim", "tint", "edge_tint"]


## Keeps a solid projection's depth pass on the lit pass's reveal and glitch, and a rigged
## figure's reveal span on its feet and head while it bobs, turns and collapses.
func _sync_projection() -> void:
	if _figure_depth == null or _figure_mat == null: return
	if _figure_world_height > 0.0 and is_instance_valid(_figure) and _figure.is_inside_tree():
		var bottom := _figure.global_position.y
		_figure_mat.set_shader_parameter("reveal_bottom", bottom)
		_figure_mat.set_shader_parameter("reveal_top", bottom + _figure_world_height * _figure.global_transform.basis.y.length())
	KIT.sync_holo(_figure_depth)
	for depth in _figure_surfaces:
		var lit := depth.next_pass as ShaderMaterial
		for key in FIGURE_SYNCED: lit.set_shader_parameter(key, _figure_mat.get_shader_parameter(key))
		KIT.sync_holo(depth)


## Scenery: a terrain scan of the place, projected in the table's cool ink (hostiles are amber),
## materializing bottom-up like the figures. The river is a flat projected channel. A key
## with nothing on file gets the same "no match" readout as an unknown enemy.
func _build_prop(props: Dictionary) -> void:
	var key := str(props.get("key", "")).strip_edges().to_lower().replace(" ", "_").replace("-", "_")
	var shape: Dictionary = part.call("prop_shape") if part.has_method("prop_shape") else {"h": 1.0, "r": 0.4, "kind": "mid"}
	var terrain := _tint(KIT.color(theme, "terrain", KIT.color(theme, "accent", KIT.ICE)))
	var intensity := float(_knob("intensity", 0.4))
	_figure_holder = Node3D.new()
	_figure_holder.name = "Projection"
	_root.add_child(_figure_holder)
	var visual := _visual("Prop", key)
	var mesh := visual as Mesh
	var top := float(shape.get("h", 1.0))
	if str(shape.get("kind", "")) == "flat" and SHAPES_KNOWN.has(key):
		# a projected channel: lit banks and flow chevrons running downstream on the glass
		var plane := PlaneMesh.new()
		plane.size = Vector2(float(shape.get("length", 5.6)), float(shape.get("width", 0.7)))
		_figure_mat = ShaderMaterial.new()
		_figure_mat.shader = CHANNEL_SHADER
		_figure_mat.set_shader_parameter("tint", terrain)
		_figure_mat.set_shader_parameter("edge_tint", terrain.lerp(Color.WHITE, 0.6))
		_figure_mat.set_shader_parameter("channel_length", plane.size.x)
		_figure_mat.set_shader_parameter("intensity", 1.0)
		_figure_mat.set_shader_parameter("reveal", 1.0)
		_figure_mat.set_shader_parameter("glitch", 0.0)
		_figure = KIT.mesh_node(plane, _figure_mat, Vector3(0, 0.012, 0))
		_figure.name = "Channel"
		_figure_holder.add_child(_figure)
		_reveal(_figure_mat, [], false)
	elif visual is PackedScene:
		# the dungeon's own scenery model, scanned onto the glass in the table's cool ink
		var piece := (visual as PackedScene).instantiate() as Node3D
		# a plain subtree, not an instance: a baked scene must keep the cleared material overrides
		piece.scene_file_path = ""
		for light in piece.find_children("*", "Light3D", true, false):
			light.get_parent().remove_child(light)
			light.queue_free()
		for particles in piece.find_children("*", "GPUParticles3D", true, false) + piece.find_children("*", "CPUParticles3D", true, false):
			(particles as Node3D).visible = false
		var piece_scale := float(_knob("model_scale", 1.0))
		piece.scale *= piece_scale
		top = maxf(_model_height(piece), 0.2)
		_emitter_node = _emitter(_root, clampf(float(shape.get("r", 0.4)) * 0.55, 0.14, 0.5), terrain, 0.0)
		_figure_mat = KIT.holo(terrain, intensity, float(_knob("body", 0.06)))
		_figure_mat.set_shader_parameter("scan_density", 46.0)
		_figure_mat.set_shader_parameter("scan_strength", float(_knob("scan_strength", 0.12)))
		_figure_mat.set_shader_parameter("fresnel_power", 1.8)
		_figure_depth = KIT.holo_solid(_figure_mat, true)
		_figure_world_height = top / piece_scale * 1.04
		KIT.holo_detail(_figure_mat, piece)
		_project_figure(piece)
		piece.name = "Scan"
		piece.position.y = 0.04
		_figure_holder.add_child(piece)
		_figure = piece
		_reveal(_figure_mat, [], false)
	elif mesh != null:
		top = maxf(mesh.get_aabb().end.y, 0.2)
		_emitter_node = _emitter(_root, clampf(float(shape.get("r", 0.4)) * 0.55, 0.14, 0.5), terrain, 0.0)
		_figure_mat = KIT.holo(terrain, intensity, float(_knob("body", 0.06)))
		_figure_mat.set_shader_parameter("reveal_top", top * 1.02)
		_figure_depth = KIT.holo_solid(_figure_mat)
		_figure = KIT.mesh_node(mesh, _figure_depth, Vector3(0, 0.04, 0))
		_figure.name = "Scan"
		_figure_holder.add_child(_figure)
		_reveal(_figure_mat, [], false)
	else:
		_emitter_node = _emitter(_root, 0.26, terrain, 0.0)
		top = 1.0
		_unknown_standee(key, top, terrain)
	var text := PROP.label_words(str(props.get("label", "")))
	if not text.is_empty():
		var tag := KIT.label(text.to_upper(), 64, 0.0034, KIT.font(theme, true), KIT.ice(theme))
		tag.name = "PlaceName"
		tag.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		tag.position = Vector3(0, top + 0.22, 0)
		KIT.fit(tag, 64, maxf(2.2, float(shape.get("r", 0.4)) * 4.0), 30)
		_root.add_child(tag)
		PROP.LABEL_DECLUTTER.register(tag, "both", 1)
		_reveal(_figure_mat, [tag], false)


## Unknown model key: the projector has nothing on file, so it says so and shows the name.
func _unknown_standee(model: String, height: float, hostile: Color) -> void:
	var size := Vector2(height * 0.66, height)
	var standee := _panel(_figure_holder, size, hostile, {"chamfer": 0.07, "tick_length": 0.09, "fill": Color(0.05, 0.04, 0.03, 0.62), "header": 0.08})
	var holder: Node3D = standee.holder
	holder.position.y = 0.06
	var mat: ShaderMaterial = standee.mat
	mat.set_shader_parameter("texture_mix", 0.85)
	mat.set_shader_parameter("art", KIT.tex("glyph_unknown"))
	var glyph_px := size.x * 0.5
	mat.set_shader_parameter("art_rect", Vector4(0.25, 0.18, 0.5, glyph_px / size.y))
	mat.set_shader_parameter("glitch", 0.12)
	var header := KIT.label("NO MATCH IN DATABASE", 26, 0.0012, KIT.font(theme, false), KIT.VOID)
	header.position = Vector3(0, size.y - 0.04, 0.002)
	KIT.fit(header, 26, size.x * 0.86, 16)
	var title := KIT.label(KIT.humanize(model if not model.is_empty() else "unknown").to_upper(), 72, 0.0016, KIT.font(theme, true), KIT.ice(theme), size.x * 0.86)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	KIT.fit(title, 72, size.x * 0.86, 30)
	title.position = Vector3(0, size.y * 0.4, 0.002)
	# above the emitter ring, which stands in front of the standee's foot
	var sub := KIT.label("SIGNAL UNVERIFIED\nPROJECTING NAME ONLY", 24, 0.0012, KIT.font(theme, false), hostile)
	sub.position = Vector3(0, size.y * 0.25, 0.002)
	for l in [header, title, sub]: holder.add_child(l)
	_figure_mat = mat
	_reveal(mat, [header, title, sub])


## Arms a stock KayKit skeleton with the blade and shield the dungeon miniatures carry.
func _equip(figure: Node3D) -> void:
	var skeletons := figure.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty(): return
	var skeleton := skeletons[0] as Skeleton3D
	for entry in GEAR:
		if skeleton.find_bone(entry[0]) < 0 or not ResourceLoader.exists(entry[1]): continue
		var attach := BoneAttachment3D.new()
		attach.bone_name = entry[0]
		skeleton.add_child(attach)
		attach.add_child((load(entry[1]) as PackedScene).instantiate())


## Height above its origin of everything a model draws, in its parent's units (its own scale
## included), before it enters the tree.
static func _model_height(model: Node3D) -> float:
	var top := 0.0
	var meshes: Array = model.find_children("*", "MeshInstance3D", true, false)
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi.mesh == null: continue
		var xform := Transform3D.IDENTITY
		var walk: Node = mi
		while walk != null and walk != model:
			if walk is Node3D: xform = (walk as Node3D).transform * xform
			walk = walk.get_parent()
		xform = model.transform * xform
		var box := mi.mesh.get_aabb()
		if box.size.length() > 12.0: continue
		for i in 8: top = maxf(top, (xform * box.get_endpoint(i)).y - model.position.y)
	return top


## The theme's own resource for a vocabulary key (part_visuals), or null for an unknown key.
func _visual(part_type: String, key: String) -> Resource:
	if theme != null and theme.has_method("visual"): return theme.call("visual", part_type, key)
	return null


## A per-part knob from the theme's part_styles (scifi/theme.tres), else the built-in default.
func _knob(key: String, fallback: Variant) -> Variant:
	if theme != null and theme.has_method("style"): return theme.call("style", kind, key, fallback)
	return fallback


## The inspector's colour swatch (the part's tint), or the fallback when none is set.
func _tint(fallback: Color) -> Color:
	var text := str(part.get_meta("openui_props", {}).get("tint", "")).strip_edges()
	return Color.from_string(text, fallback) if not text.is_empty() else fallback


func _make_reticle(at: Vector3, size: Vector2) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = KIT.tex("reticle")
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.no_depth_test = true
	sprite.render_priority = 8
	sprite.pixel_size = size.y / 256.0
	sprite.modulate = Color(KIT.ice(theme), 0.0)
	sprite.position = at
	sprite.visible = false
	return sprite


func _build_item(props: Dictionary) -> void:
	var model := str(props.get("model", props.get("name", ""))).strip_edges().to_lower()
	var scene := _visual("Item", model) as PackedScene
	var known := scene != null
	if scene == null: scene = _visual("Item", "crate") as PackedScene
	var tint := _tint(KIT.cyan(theme))
	_emitter(_root, 0.17, tint, 0.16)
	_figure_holder = Node3D.new()
	_figure_holder.name = "Ware"
	_root.add_child(_figure_holder)
	if scene != null:
		_ware = scene.instantiate() as Node3D
	else:
		# a data-only subclass without wares: a plain supply box
		var box := BoxMesh.new()
		box.size = Vector3(0.3, 0.28, 0.3)
		_ware = Node3D.new()
		_ware.add_child(KIT.mesh_node(box, KIT.solid(KIT.color(theme, "hull", KIT.HULL), 0.55), Vector3(0, 0.14, 0)))
	_ware.name = "Ware"
	_ware.position.y = 0.1
	_ware.rotation.y = _bob_phase
	_figure_holder.add_child(_ware)
	_solids.append(_ware)
	_reticle = _make_reticle(Vector3(0, 0.3, 0), Vector2(0.5, 0.55))
	_figure_holder.add_child(_reticle)
	var price := int(props.get("price", 0))
	var owned := bool(props.get("owned", false))
	var plate_w := float(_knob("plate_width", 0.5))
	var plate := _panel(_root, Vector2(plate_w, 0.15), tint, {"chamfer": 0.025, "tick_length": 0.045})
	var holder: Node3D = plate.holder
	holder.position = Vector3(0, 0.0, 0.2)
	holder.rotation.x = -0.5
	var title := KIT.label(str(props.get("name", "Item")).to_upper(), 46, 0.0013, KIT.font(theme, true), KIT.ice(theme))
	KIT.fit(title, 46, plate_w - 0.06, 24)
	title.position = Vector3(0, 0.1, 0.002)
	holder.add_child(title)
	var class_name_text := str(MODELS.WARE_NAMES.get(model, "SALVAGE"))
	if class_name_text == str(props.get("name", "")).to_upper(): class_name_text = "SALVAGE"
	var sub_text := "ACQUIRED" if owned else ("%d CR" % price if price > 0 else ("UNCATALOGUED" if not known else class_name_text))
	var rarity := str(props.get("rarity", "")).strip_edges().to_upper()
	if not rarity.is_empty() and rarity != "COMMON" and not owned: sub_text += "  ·  " + rarity
	var sub := KIT.label(sub_text, 32, 0.0012, KIT.font(theme, false), tint if not owned else KIT.color(theme, "muted", KIT.MUTED))
	KIT.fit(sub, 32, plate_w - 0.06, 18)
	sub.position = Vector3(0, 0.043, 0.002)
	holder.add_child(sub)
	_reveal(plate.mat, [title, sub])


func _build_tag(props: Dictionary, parent: Node3D, at: Vector3, sign := false) -> void:
	var tint := KIT.cyan(theme)
	var plate := _panel(parent, Vector2(0.42, 0.16), tint, {"chamfer": 0.025, "tick_length": 0.045, "header": 0.0})
	var holder: Node3D = plate.holder
	holder.position = at
	if sign:
		# a standalone tag is the stall's sign: it hangs above and behind the wares
		_emitter(_root, 0.06, tint, 0.0).position = Vector3(0, 0.0, -0.42)
		holder.position = Vector3(0, 0.44, -0.42)
		var stem := KIT.quad(Vector2(0.004, 0.44), KIT.emissive(tint, 1.2))
		stem.position = Vector3(0, 0.22, -0.42)
		_root.add_child(stem)
	var text := KIT.label(str(props.get("text", "")).to_upper(), 40, 0.0012, KIT.font(theme, true), KIT.ice(theme))
	KIT.fit(text, 40, 0.38, 20)
	text.position = Vector3(0, 0.105, 0.002)
	holder.add_child(text)
	var labels: Array = [text]
	var price_value: Variant = props.get("price", null)
	if price_value != null and int(price_value) > 0:
		var p := KIT.label("%d CR" % int(price_value), 34, 0.0012, KIT.font(theme, false), tint)
		p.position = Vector3(0, 0.045, 0.002)
		holder.add_child(p)
		labels.append(p)
	else:
		var p := KIT.label("REQUISITION", 26, 0.0012, KIT.font(theme, false), KIT.color(theme, "muted", KIT.MUTED))
		p.position = Vector3(0, 0.045, 0.002)
		holder.add_child(p)
		labels.append(p)
	_reveal(plate.mat, labels)


const GLYPHS := ["star", "moon", "sun", "eye", "key"]


func _build_card(props: Dictionary) -> void:
	var host := part.get("_card_root") as Node3D
	var parent := Node3D.new()
	parent.name = "ScifiCard"
	_attach_external(parent, host)
	var size: Vector2 = _knob("size", Vector2(0.54, 0.72))
	var tint := KIT.cyan(theme)
	var card := _panel(parent, size, tint, {"chamfer": 0.05, "tick_length": 0.07, "header": 0.05, "fill": Color(0.03, 0.06, 0.11, 0.86)})
	var holder: Node3D = card.holder
	_card_mat = card.mat
	var icon_name := str(props.get("icon", ""))
	if not GLYPHS.has(icon_name):
		icon_name = GLYPHS[absi(str(props.get("label", "")).hash()) % GLYPHS.size()]
	_card_mat.set_shader_parameter("texture_mix", 1.0)
	_card_mat.set_shader_parameter("art", KIT.tex("glyph_" + icon_name))
	var glyph := 0.17
	_card_mat.set_shader_parameter("art_rect", Vector4(0.5 - glyph / size.x * 0.5, 0.13, glyph / size.x, glyph / size.y))
	var index := KIT.label("ROUTE", 30, 0.0011, KIT.font(theme, false), KIT.VOID)
	index.position = Vector3(0, size.y - 0.026, 0.002)
	holder.add_child(index)
	var title := KIT.label(str(props.get("label", "")).to_upper(), 52, 0.0012, KIT.font(theme, true), KIT.ice(theme), size.x * 0.86)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	KIT.fit(title, 52, size.x * 0.86, 34)
	title.position = Vector3(0, size.y * 0.5, 0.002)
	holder.add_child(title)
	var lines := 1 if KIT.text_width(title) <= size.x * 0.86 else 2
	var hint := KIT.label(str(props.get("hint", "")), 34, 0.0012, KIT.FONT_TEXT, tint.lerp(KIT.ice(theme), 0.35), size.x * 0.82)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	hint.position = Vector3(0, size.y * 0.5 - lines * title.font_size * title.pixel_size * 1.2 - 0.02, 0.002)
	holder.add_child(hint)
	_reveal(_card_mat, [index, title, hint])


func _build_note(props: Dictionary) -> void:
	var size: Vector2 = _knob("size", Vector2(0.56, 0.66))
	var tint := KIT.cyan(theme)
	var bar := KIT.mesh_node(KIT.box(Vector3(size.x * 0.7, 0.02, 0.05)), KIT.solid(KIT.color(theme, "outline", KIT.STEEL).darkened(0.3), 0.4, 0.4), Vector3(0, 0.01, 0))
	_root.add_child(bar)
	_root.add_child(KIT.mesh_node(KIT.box(Vector3(size.x * 0.62, 0.006, 0.012)), KIT.emissive(tint, 2.0), Vector3(0, 0.022, 0.012)))
	var note := _panel(_root, size, tint, {"chamfer": 0.05, "tick_length": 0.07, "header": 0.06, "fill": Color(0.03, 0.06, 0.11, 0.86)})
	var holder: Node3D = note.holder
	holder.position.y = 0.06
	var difficulty := str(props.get("difficulty", "")).strip_edges()
	var kicker := KIT.label(("BRIEF · RISK " + difficulty.to_upper()) if not difficulty.is_empty() else "BRIEF", 30, 0.0011, KIT.font(theme, false), KIT.VOID)
	kicker.position = Vector3(0, size.y - 0.03, 0.002)
	holder.add_child(kicker)
	var title := KIT.label(str(props.get("title", "")).to_upper(), 52, 0.0012, KIT.font(theme, true), KIT.ice(theme), size.x * 0.86)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	KIT.fit(title, 52, size.x * 0.86, 32)
	title.position = Vector3(0, size.y - 0.12, 0.002)
	holder.add_child(title)
	var body := KIT.label(str(props.get("body", "")), 32, 0.0012, KIT.FONT_TEXT, KIT.ice(theme).lerp(tint, 0.25), size.x * 0.82)
	# Label3D pivots on its alignment: a left-aligned block starts at the node's origin
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	body.position = Vector3(-size.x * 0.41, size.y - 0.18, 0.002)
	holder.add_child(body)
	var labels: Array = [kicker, title, body]
	var reward := str(props.get("reward", ""))
	if not reward.is_empty():
		var chip := _panel(holder, Vector2(size.x * 0.8, 0.08), tint, {"chamfer": 0.018, "tick_length": 0.03, "fill": Color(0.25, 0.88, 0.91, 0.14), "priority": 2})
		(chip.holder as Node3D).position = Vector3(0, 0.04, 0.001)
		var r := KIT.label("REWARD  " + reward.to_upper(), 30, 0.0012, KIT.font(theme, false), KIT.ice(theme))
		KIT.fit(r, 30, size.x * 0.74, 18)
		r.position = Vector3(0, 0.04, 0.003)
		(chip.holder as Node3D).add_child(r)
		labels.append(r)
		_reveal(chip.mat, [])
	if not difficulty.is_empty() and ["hard", "deadly", "high", "extreme", "lethal"].has(difficulty.to_lower()):
		note.mat.set_shader_parameter("line", KIT.amber(theme))
	_reveal(note.mat, labels)


func _build_say(props: Dictionary) -> void:
	var rig := part.get("_rig") as Node3D
	var parent := Node3D.new()
	parent.name = "ScifiComms"
	_attach_external(parent, rig)
	var size := Vector2(1.12, 0.5)
	var tint := KIT.cyan(theme)
	var panel := _panel(parent, size, tint, {"chamfer": 0.05, "tick_length": 0.08, "header": 0.075})
	var holder: Node3D = panel.holder
	holder.position.y = -size.y * 0.5
	var speaker := KIT.label("COMMS // " + str(props.get("speaker", "")).to_upper(), 30, 0.0012, KIT.font(theme, false), KIT.VOID)
	speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	speaker.position = Vector3(-size.x * 0.44, size.y - 0.037, 0.002)
	holder.add_child(speaker)
	var text := KIT.label(str(props.get("text", "")), 44, 0.0013, KIT.FONT_TEXT, KIT.ice(theme), size.x * 0.88)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text.position = Vector3(-size.x * 0.44, size.y - 0.1, 0.002)
	holder.add_child(text)
	_reveal(panel.mat, [speaker, text])


## Credits: hex chips in short stacks, and the sum lit on the table in front of them.
func _build_coins(props: Dictionary) -> void:
	var amount := maxi(0, int(props.get("amount", 0)))
	var count := clampi(amount / 4, 3, 16)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(statement_id)
	var chips := Node3D.new()
	chips.name = "Credits"
	_root.add_child(chips)
	var stacks := [Vector3(-0.08, 0, 0.0), Vector3(0.07, 0, 0.05), Vector3(0.0, 0, -0.08), Vector3(0.13, 0, -0.05)]
	var hull := KIT.solid(KIT.color(theme, "hull", KIT.HULL), 0.4, 0.3)
	var dark := KIT.solid(KIT.color(theme, "outline", KIT.STEEL), 0.45, 0.3)
	var chip_mesh := KIT.cached("chip", func() -> ArrayMesh: return KIT.merge([[KIT.cyl(0.042, 0.042, 0.014, 6), KIT.xf(Vector3(0, 0.007, 0))]]))
	var core_mesh := KIT.cached("chip_core", func() -> ArrayMesh: return KIT.merge([[KIT.cyl(0.018, 0.018, 0.0155, 6), KIT.xf(Vector3(0, 0.007, 0))]]))
	var core_mat := KIT.emissive(KIT.cyan(theme), 2.0)
	for i in count:
		var base: Vector3 = stacks[i % stacks.size()]
		var level := i / stacks.size()
		var at := base + Vector3(rng.randf_range(-0.006, 0.006), level * 0.0145, rng.randf_range(-0.006, 0.006))
		var chip := KIT.mesh_node(chip_mesh, hull if (i + level) % 3 != 0 else dark, at)
		chip.rotation.y = rng.randf() * TAU
		chips.add_child(chip)
		chip.add_child(KIT.mesh_node(core_mesh, core_mat))
	_solids.append(chips)
	var label := KIT.label("%d CR" % amount, 50, 0.0014, KIT.font(theme, true), KIT.ice(theme))
	label.rotation.x = -PI * 0.5
	label.position = Vector3(0.02, 0.004, 0.19)
	_root.add_child(label)
	var rule := KIT.floor_strip(Vector2(0.3, 0.004), KIT.emissive(KIT.cyan(theme), 1.6), 0.003)
	rule.position.z = 0.235
	_root.add_child(rule)


func _build_dice(props: Dictionary) -> void:
	var tint := KIT.cyan(theme)
	# the landing zone is the dice part's own tray, outlined on the glass
	var zone := KIT.panel(Vector2(0.84, 0.66), tint, {"chamfer": 0.06, "tick_length": 0.1, "fill": Color(0.02, 0.06, 0.1, 0.35), "glow": 1.3, "priority": 0})
	_root.add_child(KIT.floor_strip(Vector2(0.84, 0.66), zone, 0.004))
	# the die's kind is lit flat on the glass at the tray's near edge
	var sides := str(props.get("sides", "d6")).to_upper()
	var count := int(props.get("count", 1))
	var head_size := int(_knob("label_size", 56))
	var head := KIT.label(("ROLL · %d%s" % [count, sides]) if count > 1 else "ROLL · " + sides, head_size, 0.0016, KIT.font(theme, true), tint)
	head.rotation.x = -PI * 0.5
	head.position = Vector3(-0.38, 0.006, 0.4)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_root.add_child(head)
	# the result floats over the tray, big, once the die settles
	_roll_label = KIT.label("", 120, 0.0022, KIT.font(theme, true), KIT.ice(theme))
	_roll_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_roll_label.position = Vector3(0, 0.5, 0)
	_roll_label.outline_size = 18
	_roll_label.outline_modulate = Color(KIT.cyan(theme), 0.35)
	_root.add_child(_roll_label)
	_reveal(zone, [head])


func _build_map(props: Dictionary) -> void:
	var tint := KIT.cyan(theme)
	var size := Vector2(1.34, 0.92)
	var chart := KIT.panel(size, tint, {"chamfer": 0.08, "tick_length": 0.12, "fill": Color(0.02, 0.06, 0.1, 0.5), "glow": 1.3, "priority": 0})
	var sheet := KIT.floor_strip(size, chart, 0.004)
	# PlaneMesh UVs run the same way as the quad's, so the chamfers land top-left / bottom-right
	_root.add_child(sheet)
	_reveal(chart, [])
	# the chart's legend runs along its near edge, where no landmark can stand in front of it
	var title_size := int(_knob("title_size", 44))
	var title := KIT.label("SECTOR CHART", title_size, 0.0014, KIT.font(theme, true), tint)
	title.rotation.x = -PI * 0.5
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.position = Vector3(-size.x * 0.5 + 0.1, 0.006, size.y * 0.5 + 0.05)
	_root.add_child(title)
	var nodes: Array = props.get("nodes", []) if props.get("nodes", []) is Array else []
	var paths: Array = props.get("paths", []) if props.get("paths", []) is Array else []
	var legend := KIT.label("%02d NODES · %02d ROUTES" % [nodes.size(), paths.size()], int(title_size * 0.66), 0.0014, KIT.font(theme, false), KIT.color(theme, "muted", KIT.MUTED))
	legend.rotation.x = -PI * 0.5
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	legend.position = Vector3(size.x * 0.5 - 0.1, 0.006, size.y * 0.5 + 0.047)
	_root.add_child(legend)
	(_reveals[-1].labels as Array).append_array([title, legend])
	call_deferred("_dress_map_markers")


func _dress_map_markers() -> void:
	if part == null or _leaving: return
	var points: Dictionary = part.get("_node_points") if part.get("_node_points") is Dictionary else {}
	var markers: Dictionary = part.get("_node_markers") if part.get("_node_markers") is Dictionary else {}
	var props: Dictionary = part.get_meta("openui_props", {})
	var tint := KIT.cyan(theme)
	var kinds := {}
	var names := {}
	for node_data in props.get("nodes", []):
		if node_data is Dictionary:
			kinds[str(node_data.get("id", ""))] = str(node_data.get("kind", "road")).to_lower()
			names[str(node_data.get("id", ""))] = str(node_data.get("name", node_data.get("id", "")))
	var current := str(props.get("current", ""))
	var i := 0
	for id in markers:
		var marker := markers[id] as Node3D
		if marker == null or not is_instance_valid(marker): continue
		if marker.has_node("ScifiLandmark"): continue
		var holder := Node3D.new()
		holder.name = "ScifiLandmark"
		_attach_external(holder, marker)
		var here := str(id) == current
		var mat := KIT.holo(KIT.ice(theme) if here else tint, 0.7, 0.04)
		mat.set_shader_parameter("reveal_top", 0.36)
		var mesh := KIT.mesh_node(MODELS.landmark(MODELS.landmark_kind(str(kinds.get(id, "road")))), mat)
		holder.add_child(mesh)
		var pad := KIT.mesh_node(KIT.cached("map_pad", func() -> ArrayMesh: return KIT.merge([[KIT.ring(0.1, 0.108, 6, 3), KIT.xf(Vector3(0, 0.003, 0), Vector3(0, 30, 0), Vector3(1, 0.1, 1))]])), KIT.emissive(tint, 1.6))
		holder.add_child(pad)
		var label := KIT.label(str(names.get(id, id)).to_upper(), int(_knob("label_size", 50)), 0.0013, KIT.font(theme, true), KIT.ice(theme))
		label.rotation.x = -PI * 0.5
		label.position = Vector3(0, 0.005, 0.15)
		holder.add_child(label)
		if _projected:
			KIT.materialize(self, mat, 0.08 * i, 0.6)
		else:
			mat.set_shader_parameter("reveal", 0.0)
			label.modulate.a = 0.0
		_reveal(mat, [label], false)
		if _projected:
			label.modulate.a = 0.0
			create_tween().tween_property(label, "modulate:a", 1.0, 0.25).set_delay(0.08 * i + 0.3)
		i += 1
	# lit dashed routes between places
	var dash_mat := KIT.emissive(tint, 1.5)
	for edge in props.get("paths", []):
		if not edge is Array or edge.size() < 2: continue
		var a: Variant = points.get(str(edge[0]))
		var b: Variant = points.get(str(edge[1]))
		if not a is Vector3 or not b is Vector3: continue
		var start := a as Vector3
		var finish := b as Vector3
		var segment := finish - start
		var steps := maxi(4, int(segment.length() / 0.05))
		for s in range(1, steps):
			var t := float(s) / float(steps)
			var pos := start.lerp(finish, t)
			if pos.distance_to(start) < 0.13 or pos.distance_to(finish) < 0.13: continue
			var dash := KIT.floor_strip(Vector2(0.026, 0.008), dash_mat, 0.0)
			dash.position = Vector3(pos.x, 0.007, pos.z)
			dash.rotation.y = -atan2(segment.z, segment.x)
			_root.add_child(dash)
	# the player's marker rides the original figurine, so its hops come for free
	var figurine := part.get("_figurine") as Node3D
	if figurine != null and not figurine.has_node("ScifiPawn"):
		var holder := Node3D.new()
		holder.name = "ScifiPawn"
		_attach_external(holder, figurine)
		var chevron := Sprite3D.new()
		chevron.texture = KIT.tex("chevron")
		chevron.pixel_size = 0.1 / 128.0
		chevron.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		chevron.shaded = false
		chevron.modulate = KIT.ice(theme) * 1.5
		chevron.position.y = 0.2
		chevron.rotation.x = PI
		chevron.render_priority = 7
		holder.add_child(chevron)
		var you := KIT.mesh_node(KIT.cached("pawn_ring", func() -> ArrayMesh: return KIT.merge([[KIT.ring(0.05, 0.058, 16, 3), KIT.xf(Vector3(0, 0.004, 0), Vector3.ZERO, Vector3(1, 0.1, 1))]])), KIT.emissive(KIT.ice(theme), 2.4))
		holder.add_child(you)
		_pawn = holder
		var bob := chevron.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		bob.tween_property(chevron, "position:y", 0.25, 0.7)
		bob.tween_property(chevron, "position:y", 0.2, 0.7)


# ------------------------------------------------------------------ live state

func _update_live(props: Dictionary) -> void:
	match kind:
		"Enemy": _update_enemy(props)
		"Dice": _update_dice()


func _update_enemy(props: Dictionary) -> void:
	var max_hp := maxi(1, int(props.get("max_hp", props.get("hp", 1))))
	var hp := clampi(int(props.get("hp", max_hp)), 0, max_hp)
	if _hp_label != null: _hp_label.text = "%02d/%02d" % [hp, max_hp]
	var lit := int(ceil(float(hp) / float(max_hp) * _segments.size()))
	for i in _segments.size():
		_segments[i].material_override = _segment_on if i < lit else _segment_off
	if _hp >= 0 and hp < _hp and hp > 0: _hit()
	if hp <= 0 and not _dead and _hp >= 0: _glitch_out(false)
	elif hp <= 0 and _hp < 0: _glitch_out(true)
	_hp = hp


## Hit: the projection tears sideways for a few frames and the plate flashes.
func _hit() -> void:
	if _figure_mat != null: KIT.glitch(self, _figure_mat, 0.9, 0.36)
	if _plate_mat != null:
		_plate_mat.set_shader_parameter("glow", 4.0)
		create_tween().tween_property(_plate_mat, "shader_parameter/glow", 1.6, 0.4)
	if _figure_holder != null:
		var tween := create_tween()
		tween.tween_property(_figure_holder, "position:x", 0.04, 0.04)
		tween.tween_property(_figure_holder, "position:x", -0.03, 0.05)
		tween.tween_property(_figure_holder, "position:x", 0.0, 0.08)


## Death: the hologram glitches, collapses to a scan line like a CRT powering off, and the
## plate reports the lost signal.
func _glitch_out(instant: bool) -> void:
	_dead = true
	if _plate_status != null:
		_plate_status.text = "SIGNAL LOST"
		_plate_status.modulate = Color(KIT.color(theme, "muted", KIT.MUTED), _plate_status.modulate.a)
	if _plate_title != null:
		var width := KIT.text_width(_plate_title)
		var strike := KIT.quad(Vector2(width, 0.008), KIT.emissive(_hostile(), 2.0))
		strike.position = _plate_title.position + Vector3(width * 0.5, -0.004, 0.002)
		_plate_title.get_parent().add_child(strike)
		_plate_title.modulate = Color(KIT.color(theme, "muted", KIT.MUTED), _plate_title.modulate.a)
		if not instant:
			strike.scale.x = 0.001
			strike.position.x = _plate_title.position.x
			var st := create_tween().set_parallel(true)
			st.tween_property(strike, "scale:x", 1.0, 0.25).set_delay(0.3)
			st.tween_property(strike, "position:x", _plate_title.position.x + width * 0.5, 0.25).set_delay(0.3)
	if _plate_mat != null: _plate_mat.set_shader_parameter("fade", 0.7)
	if _level_chip != null: _level_chip.set_shader_parameter("fade", 0.5)
	for b in _beams:
		if is_instance_valid(b): (b.material_override as ShaderMaterial).set_shader_parameter("strength", 0.0)
	# the projector goes dark: its lit ring and lens fall back to bare metal
	if _emitter_node != null:
		var cold := KIT.solid(KIT.color(theme, "muted", KIT.MUTED).darkened(0.5), 0.6)
		for i in range(1, mini(3, _emitter_node.get_child_count())):
			(_emitter_node.get_child(i) as MeshInstance3D).material_override = cold
	if _figure_holder == null: return
	if instant:
		_figure_holder.scale = Vector3(1.3, 0.01, 1.3)
		_figure_holder.visible = false
		return
	var tween := create_tween()
	if _figure_mat != null:
		tween.tween_property(_figure_mat, "shader_parameter/glitch", 1.0, 0.05)
		tween.tween_interval(0.3)
	tween.tween_property(_figure_holder, "scale", Vector3(1.35, 0.015, 1.35), 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tween.tween_property(_figure_holder, "scale", Vector3(0.001, 0.015, 0.001), 0.14).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void: _figure_holder.visible = false)


func _update_dice() -> void:
	if _roll_label == null: return
	var rolling := bool(part.get("_rolling")) if part.get("_rolling") != null else false
	var total := int(part.get("_last_total")) if part.get("_last_total") != null else -1
	var text := "· · ·" if rolling else ("%d" % total if total > 0 else "")
	if _roll_label.text == text: return
	_roll_label.text = text
	if total > 0 and not rolling:
		# the number punches in hot and settles
		_roll_label.modulate = Color(1.6, 1.8, 1.9, 1.0)
		_roll_label.scale = Vector3.ONE * 1.5
		var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tween.tween_property(_roll_label, "scale", Vector3.ONE, 0.35)
		tween.tween_property(_roll_label, "modulate", KIT.ice(theme), 0.6)
	else:
		_roll_label.modulate = KIT.color(theme, "muted", KIT.MUTED)


func _follow(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	match kind:
		"Enemy":
			# projections turn to the viewer like the dungeon miniatures do, and hover
			var cam := get_viewport().get_camera_3d()
			if cam != null and not _dead:
				var local := part.to_local(cam.global_position)
				var yaw := atan2(local.x, local.z) + _yaw_offset
				_root.rotation.y = lerp_angle(_root.rotation.y, yaw, 1.0 - exp(-delta * 6.0))
			if _figure != null and not _dead: _figure.position.y = 0.05 + 0.012 * sin(t * 1.6 + _bob_phase)
		"Item":
			if _ware != null:
				_ware.rotation.y += delta * 0.45
				_ware.position.y = 0.1 + 0.01 * sin(t * 1.4 + _bob_phase)
			var visual := part.get("_visual") as Node3D
			if visual != null and bool(part.get("_lifted")):
				_root.global_position = visual.global_position
				_root.scale = visual.scale
				_root.visible = visual.visible
		"Dice":
			_update_dice()
			_seat_dice()


## The die is drawn larger than its physics body, so it reads as an object on the glass and
## not a speck beside the holograms, and dropped onto the glass instead of the hidden felt.
## Every frame, because it rolls.
func _seat_dice() -> void:
	var sides := 20 if str(part.get_meta("openui_props", {}).get("sides", "d6")).to_lower() == "d20" else 6
	var rest: float = part.call("_rest_height", sides) if part.has_method("_rest_height") else 0.08
	var drop := 0.01
	for body in part.find_children("*", "RigidBody3D", true, false):
		var rot := (body as Node3D).transform.basis.orthonormalized()
		var lift := rot.inverse() * Vector3.UP * ((DIE_SCALE - 1.0) * rest - drop)
		for child in body.get_children():
			if not (child is MeshInstance3D or child is Label3D): continue
			if not child.has_meta(DIE_BASE_META): child.set_meta(DIE_BASE_META, (child as Node3D).transform)
			var base: Transform3D = child.get_meta(DIE_BASE_META)
			var scaled := Transform3D(Basis().scaled(Vector3.ONE * DIE_SCALE), Vector3.ZERO) * base
			scaled.origin += lift
			(child as Node3D).transform = scaled


func _find_view() -> Node:
	var node := get_parent()
	while node != null:
		if node is OpenUIWorldView: return node
		node = node.get_parent()
	return null
