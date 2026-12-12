extends Node3D

## The paper look of one generated part. The paper theme adds this as a child of the part:
## it hides the part's own meshes and lights (render layers only, so collisions, focus,
## animations and program state stay exactly as they were), builds a pop-up version from
## the same props, and folds it up when the part's statement completes. When the part is
## switched to another theme it folds itself down, gives the part its meshes back and leaves.

const KIT := preload("res://addons/openui_world/themes/paper/paper_kit.gd")
const PROP := preload("res://addons/openui_world/parts/prop.gd")
const HIDDEN_META := "paper_hidden_layers"
## Read by OpenUISceneryLayout.footprint (see _declare_footprint).
const FOOTPRINT_META := "openui_footprint"
const HIDDEN_LIGHT_META := "paper_hidden_cull"
## Shared with the other skins: a die visual's own transform before a theme scaled it.
const DIE_BASE_META := "openui_die_base"
const DIE_SCALE := 1.3
const BATCH_GAP_MS := 2500
const DRY_MS := 15000

## Statements that complete less than BATCH_GAP_MS apart form one batch: "what the model
## just wrote". The newest batch letters its names in vermilion; the ink dries to black
## after DRY_MS or as soon as the model starts writing the next batch.
static var batch_start_ms := -100000
static var last_written_ms := -100000

var part: Node3D
var theme: Resource
var kind := ""
var statement_id := ""

var _root := Node3D.new()
var _hinges: Array[Node3D] = []
var _signature := ""
var _written_ms := -100000
var _fresh := false
var _leaving := false
var _scan_clock := 0.0
var _folded_up := false
var _view: Node
var _accent_labels: Array[Label3D] = []
var _accent_materials: Array[ShaderMaterial] = []
var _focused := false
var _hp := -1
var _dead := false
var _halves: Array[MeshInstance3D] = []
var _figure_hinge: Node3D
var _hp_fill: MeshInstance3D
var _hp_label: Label3D
var _roll_label: Label3D
var _bob_phase := 0.0
var _map_built_for := ""
var _yaw_offset := 0.0
var _flinching := false
var _tear_pivots: Array[Node3D] = []
var _plate_title: Label3D
var _external: Array[Node] = []  # paper pieces parented inside the part's own nodes
var _finished := false
## A papercraft model (the dungeon's own 3D model rebuilt in card) instead of a flat cut-out:
## its materials (KIT.papercraft; the first is the shared ink outline) and animation player.
var _model_mats: Array[ShaderMaterial] = []
var _model_anim: AnimationPlayer


func setup(next_part: Node3D, next_theme: Resource) -> void:
	part = next_part
	theme = next_theme
	kind = str(part.get_meta("openui_type", ""))
	statement_id = str(part.get_meta("openui_statement_id", ""))
	name = "PaperSkin"
	add_to_group("paper_skin")
	# Another theme's apply_to_node() must not restyle the paper pieces while they fold away.
	set_meta("openui_theme_skip", true)
	_root.name = "PaperRoot"
	add_child(_root)
	_bob_phase = float(absi(hash(statement_id)) % 628) / 100.0
	_yaw_offset = deg_to_rad(float(absi(hash(statement_id + "yaw")) % 13) - 6.0)


func _ready() -> void:
	_view = _find_view()
	if _view != null and _view.has_signal("statement_completed"):
		_view.connect("statement_completed", _on_statement_completed)
	call_deferred("_initial_fold")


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

func _initial_fold() -> void:
	if _folded_up or _leaving: return
	# A part the model is still writing is hidden until its statement completes; it folds up
	# then (_on_statement_completed), not now while nobody can see it.
	if part != null and not part.visible: return
	# Theme switch or an already-written statement: fold up in a short cascade, no accent.
	var order := absi(hash(statement_id)) % 7
	_fold_all(0.02 * order)


func _on_statement_completed(id: String) -> void:
	if id != statement_id or _leaving: return
	_written_ms = Time.get_ticks_msec()
	if _written_ms - last_written_ms > BATCH_GAP_MS: batch_start_ms = _written_ms
	last_written_ms = _written_ms
	_fold_all(0.0)


func _fold_all(delay: float) -> void:
	_folded_up = true
	var i := 0
	for hinge in _hinges:
		if not is_instance_valid(hinge): continue
		KIT.fold_up(self, hinge, delay + 0.035 * i)
		i += 1


func _process(delta: float) -> void:
	if part == null or not is_instance_valid(part): return
	if part.get_meta("openui_theme_applied", theme) != theme:
		release(false)
		return
	if _leaving: return
	_scan_clock += delta
	if _scan_clock > 0.25:
		_scan_clock = 0.0
		_hide_originals()
	var fresh := _written_ms >= batch_start_ms and Time.get_ticks_msec() - batch_start_ms < DRY_MS
	if fresh != _fresh:
		_fresh = fresh
		_apply_accent()
	_update_focus()
	_follow(delta)


## Focus (crosshair or edit panel): the figure's ink turns vermilion and it lifts a touch.
func _update_focus() -> void:
	var focused := false
	var flag: Variant = part.get("_focused")
	if flag is bool:
		focused = flag
	for mesh in find_children("*", "MeshInstance3D", true, false):
		var m := mesh as MeshInstance3D
		if m.material_overlay != null:
			focused = true
			m.material_overlay = null
	for node in _external:
		if not is_instance_valid(node): continue
		for mesh in node.find_children("*", "MeshInstance3D", true, false):
			var m := mesh as MeshInstance3D
			if m.material_overlay != null:
				focused = true
				m.material_overlay = null
	if focused == _focused: return
	_focused = focused
	if not _model_mats.is_empty():
		_model_mats[0].set_shader_parameter("ink", KIT.color(theme, "accent", KIT.VERMILION) if focused else KIT.color(theme, "ink", KIT.INK))
	for half in _halves:
		if is_instance_valid(half): (half.material_override as ShaderMaterial).set_shader_parameter("accent", 1.0 if focused else 0.0)
	if _figure_hinge != null:
		create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(_figure_hinge, "position:y", 0.03 if focused else 0.0, 0.16)


## Leave the part (called through the theme's release_node()). Animated: the pieces fold flat
## first and the part's own look comes back when they are down. Otherwise, or when called a
## second time, everything goes at once, so nothing paper is left behind on a direct switch.
func release(animated := false) -> void:
	if _finished: return
	if _leaving or not animated or not is_inside_tree():
		_leaving = true
		_finish_release()
		return
	_leaving = true
	var tween := create_tween().set_parallel(true)
	for hinge in _hinges:
		if is_instance_valid(hinge):
			tween.tween_property(hinge, "rotation:x", -PI * 0.5, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(_finish_release)


func _finish_release() -> void:
	if _finished: return
	_finished = true
	_restore_originals()
	_free_external()
	if part != null and is_instance_valid(part):
		if part.has_meta("paper_skin") and part.get_meta("paper_skin") == self: part.remove_meta("paper_skin")
		part.remove_meta(FOOTPRINT_META)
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


## A paper piece that rides one of the part's own nodes (card holder, map marker, figurine).
func _attach_external(holder: Node3D, host: Node3D) -> void:
	holder.add_to_group("paper_skin")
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


func _hide_walk(node: Node, is_root: bool) -> void:
	if node == self or node.is_in_group("paper_skin"): return
	if not is_root and node.has_meta("openui_managed"): return  # nested parts own their skins
	if kind == "Dice" and node is RigidBody3D:
		_style_die(node as RigidBody3D)
		return
	if node is Light3D:
		var light := node as Light3D
		if not light.has_meta(HIDDEN_LIGHT_META):
			light.set_meta(HIDDEN_LIGHT_META, light.light_cull_mask)
			light.light_cull_mask = 0
	elif node is VisualInstance3D:
		var visual := node as VisualInstance3D
		if not visual.has_meta(HIDDEN_META):
			visual.set_meta(HIDDEN_META, visual.layers)
			OpenUIWorldTheme.set_render_layers(visual, 0)
	for child in node.get_children(): _hide_walk(child, false)


func _restore_originals() -> void:
	if part == null or not is_instance_valid(part): return
	_restore_walk(part, true)


func _restore_walk(node: Node, is_root: bool) -> void:
	if node == self or node.is_in_group("paper_skin"): return
	if not is_root and node.has_meta("openui_managed"): return
	if node.has_meta(HIDDEN_META):
		OpenUIWorldTheme.set_render_layers(node as VisualInstance3D, int(node.get_meta(HIDDEN_META)))
		node.remove_meta(HIDDEN_META)
	if node.has_meta(HIDDEN_LIGHT_META):
		(node as Light3D).light_cull_mask = int(node.get_meta(HIDDEN_LIGHT_META))
		node.remove_meta(HIDDEN_LIGHT_META)
	if node.has_meta("paper_die_original"):
		var mesh := node as MeshInstance3D
		mesh.material_override = node.get_meta("paper_die_original")
		node.remove_meta("paper_die_original")
	if node is Label3D and node.has_meta("paper_label_original"):
		(node as Label3D).modulate = node.get_meta("paper_label_original")
		node.remove_meta("paper_label_original")
	if node is Label3D and node.has_meta("paper_label_font"):
		(node as Label3D).font = node.get_meta("paper_label_font")
		node.remove_meta("paper_label_font")
	if node.has_meta(DIE_BASE_META):
		(node as Node3D).transform = node.get_meta(DIE_BASE_META)
		node.remove_meta(DIE_BASE_META)
	for child in node.get_children(): _restore_walk(child, false)


## The one real object on the paper table: a brass (d20) or boxwood (d6) die.
func _style_die(body: RigidBody3D) -> void:
	var d20 := str(part.get_meta("openui_props", {}).get("sides", "d6")).to_lower() == "d20"
	var first := true
	for child in body.get_children():
		if child is MeshInstance3D and first:
			first = false
			if child.has_meta("paper_die_original"): continue
			var mesh := child as MeshInstance3D
			child.set_meta("paper_die_original", mesh.material_override)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = _knob("d20", Color("c99a4e")) if d20 else _knob("d6", Color("d2ad78"))
			mat.metallic = 0.3 if d20 else 0.0
			mat.roughness = 0.46 if d20 else 0.58
			mat.metallic_specular = 0.7
			mesh.material_override = mat
		elif child is Label3D and not child.has_meta("paper_label_original"):
			# engraved numerals: the book's display serif in ink, not the sketchy dungeon face
			var number := child as Label3D
			number.set_meta("paper_label_original", number.modulate)
			number.set_meta("paper_label_font", number.font)
			number.modulate = KIT.color(theme, "ink", KIT.INK)
			number.font = KIT.font(theme, true)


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
	_hinges.clear()
	_halves.clear()
	_accent_labels.clear()
	_accent_materials.clear()
	_hp_fill = null
	_hp_label = null
	_roll_label = null
	_figure_hinge = null
	_model_mats.clear()
	_model_anim = null
	_tear_pivots.clear()
	_plate_title = null
	match kind:
		"Enemy": _build_enemy(props)
		"Item": _build_item(props)
		"MapTable": _build_map(props)
		"ChoiceCard": _build_card(props)
		"Note": _build_note(props)
		"PriceTag": _build_tag(props, _root, Vector3.ZERO)
		"Say": _build_say(props)
		"CoinPile": _build_coins(props)
		"Dice": _build_dice(props)
		"Prop": _build_prop(props)
	for hinge in _hinges: hinge.rotation.x = 0.0
	_declare_footprint()
	if not _folded_up:
		for hinge in _hinges: hinge.rotation.x = -PI * 0.5
	_apply_accent()


## The scenery layout measures parts from their meshes, and a piece lying flat before it folds
## up reaches far behind its foot: tell it the footprint of the standing pose instead.
func _declare_footprint() -> void:
	if part == null: return
	var box := AABB()
	var first := true
	for mesh_node in _root.find_children("*", "MeshInstance3D", true, false):
		var mesh := mesh_node as MeshInstance3D
		if mesh.mesh == null or not mesh.visible: continue
		var xform := Transform3D.IDENTITY
		var node: Node = mesh
		while node != null and node != part:
			if node is Node3D: xform = (node as Node3D).transform * xform
			node = node.get_parent()
		var piece := xform * mesh.get_aabb()
		box = piece if first else box.merge(piece)
		first = false
	if first: part.remove_meta(FOOTPRINT_META)
	else: part.set_meta(FOOTPRINT_META, box)


func _add_hinge(hinge: Node3D, parent: Node3D = null) -> Node3D:
	(parent if parent != null else _root).add_child(hinge)
	_hinges.append(hinge)
	return hinge


func _accent_label(l: Label3D) -> Label3D:
	_accent_labels.append(l)
	return l


func _apply_accent() -> void:
	var ink := KIT.color(theme, "ink", KIT.INK)
	var accent := KIT.color(theme, "accent", KIT.VERMILION)
	for l in _accent_labels:
		if is_instance_valid(l): l.modulate = accent if _fresh else ink
	for m in _accent_materials:
		m.set_shader_parameter("accent", 1.0 if _fresh else 0.0)


## Figure sheet split along a jagged seam into two halves that look whole until the piece dies.
func _figure(art: Texture2D, height: float, parent: Node3D, max_width := 0.0) -> Node3D:
	var built := KIT.sheet(art, height, theme, 0.008, max_width)
	# The inspector's colour swatches (the part's tint) print the figure on coloured stock.
	var tint_text := str(part.get_meta("openui_props", {}).get("tint", "")).strip_edges()
	if not tint_text.is_empty():
		var stock := KIT.color(theme, "surface", KIT.PAPER).lerp(Color.from_string(tint_text, KIT.PAPER), 0.42)
		((built.front as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("paper_color", stock)
	var hinge: Node3D = built.hinge
	var seed := float(absi(hash(statement_id)) % 100)
	# Each half of the sheet (and of its cut edge) hangs from its own pivot at the foot of
	# the seam, so a death can tear the figure open from the top and lay both halves down.
	var pivots: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "HalfLeft" if side < 0.0 else "HalfRight"
		hinge.add_child(pivot)
		pivots.append(pivot)
	_halves.clear()
	for source in [built.front, built.edge]:
		var mesh := source as MeshInstance3D
		for i in 2:
			var piece := mesh if i == 0 else mesh.duplicate() as MeshInstance3D
			var mat := (mesh.material_override as ShaderMaterial).duplicate() as ShaderMaterial
			mat.set_shader_parameter("tear_side", -1.0 if i == 0 else 1.0)
			mat.set_shader_parameter("tear_seed", seed)
			piece.material_override = mat
			if piece.get_parent() != null: piece.get_parent().remove_child(piece)
			pivots[i].add_child(piece)
			if source == built.front: _halves.append(piece)
	_tear_pivots = pivots
	var size: Vector2 = built.size
	parent.add_child(KIT.tab(size.x * 0.7, 0.05, theme))
	_add_hinge(hinge, parent)
	return hinge


func _nameplate(text: String, width: float, at: Vector3, parent: Node3D, sub := "") -> Dictionary:
	var hinge := Node3D.new()
	hinge.name = "Plate"
	hinge.position = at
	var tall := 0.15 if sub.is_empty() else 0.21
	var card := KIT.sheet(KIT.plain(), tall, theme, 0.004)
	# a plain card: stretch the quad to the wanted width
	var quad := (card.front as MeshInstance3D).mesh as QuadMesh
	quad.size = Vector2(width, tall)
	((card.edge as MeshInstance3D).mesh as QuadMesh).size = Vector2(width, tall)
	((card.front as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("world_size", Vector2(width, tall))
	var plate_hinge: Node3D = card.hinge
	hinge.add_child(plate_hinge)
	var title := KIT.label(text, 64, 0.0017, theme, true)
	KIT.fit(title, 64, width * 0.9, 28)
	title.position = Vector3(0, tall - 0.06, 0.004)
	plate_hinge.add_child(_accent_label(title))
	var sub_label: Label3D
	if not sub.is_empty():
		sub_label = KIT.label(sub, 40, 0.0017, theme, false)
		sub_label.position = Vector3(0, 0.05, 0.004)
		plate_hinge.add_child(sub_label)
	parent.add_child(hinge)
	_hinges.append(plate_hinge)
	return {"hinge": plate_hinge, "title": title, "sub": sub_label, "height": tall}


func _build_enemy(props: Dictionary) -> void:
	var model := str(props.get("model", "")).strip_edges().to_lower()
	var art := _visual_texture("Enemy", model)
	var height := float(_knob("height", 1.0)) * clampf(float(props.get("scale", 1.0)), 0.4, 2.2)
	var holder := Node3D.new()
	holder.name = "Figure"
	_root.add_child(holder)
	var scene := _visual_scene("Enemy", model)
	if scene != null:
		# the card model stands as tall as the cut-out did (part_styles.Enemy.model_height)
		var figure := scene.instantiate() as Node3D
		var natural := maxf(KIT.model_height(figure), 0.1)
		var figure_scale := float(_knob("model_height", 0.6)) * clampf(float(props.get("scale", 1.0)), 0.4, 2.2) / natural
		_figure_hinge = _paper_model(figure, holder, Transform3D(Basis().scaled(Vector3.ONE * figure_scale), Vector3.ZERO), true)
		# leaning back a little toward the reader, like a standee: the face shows under a hat or a
		# hood from the high camera over the book
		holder.rotation.x = deg_to_rad(float(_knob("model_lean", -26.0)))
	elif art != null:
		_figure_hinge = _figure(art, height, holder)
	else:
		_figure_hinge = _standee(KIT.humanize(model if not model.is_empty() else "unknown"), height * 0.86, holder)
	var plate := _nameplate(str(props.get("name", "Enemy")), float(_knob("plate_width", 0.7)), Vector3(0, 0, 0.2), _root, "hp")
	PROP.LABEL_DECLUTTER.register((plate.hinge as Node3D).get_parent() as Node3D, "side", 0)
	_plate_title = plate.title
	_hp_label = plate.sub
	_hp_label.position = Vector3(-0.2, 0.05, 0.004)
	_hp_label.font = KIT.font(theme, true)
	_hp_label.font_size = 44
	var level := int(props.get("level", 0))
	if level > 0:
		# the level is a punched vermilion seal on the plate's corner
		var seal := MeshInstance3D.new()
		var disc := QuadMesh.new()
		disc.size = Vector2(0.11, 0.11)
		seal.mesh = disc
		var seal_mat := KIT.material(KIT.tex("coin"), disc.size, theme)
		seal_mat.set_shader_parameter("paper_color", KIT.color(theme, "accent", KIT.VERMILION))
		seal.material_override = seal_mat
		seal.position = Vector3(-float(_knob("plate_width", 0.7)) * 0.5 - 0.025, (plate.height as float) - 0.02, 0.006)
		seal.rotation.z = 0.2
		(plate.hinge as Node3D).add_child(seal)
		var number := KIT.label(str(level), 46, 0.0016, theme, true)
		number.modulate = KIT.color(theme, "surface", KIT.PAPER)
		number.position = seal.position + Vector3(0, 0.004, 0.002)
		(plate.hinge as Node3D).add_child(number)
	# HP: an inked frame with a hatched fill, so damage is legible without colour
	var frame := KIT.flat(KIT.plain(), Vector2(0.34, 0.04), theme)
	frame.rotation.x = PI * 0.5
	frame.position = Vector3(0.12, 0.05, 0.0035)
	(frame.material_override as ShaderMaterial).set_shader_parameter("paper_color", KIT.color(theme, "ink", KIT.INK))
	(plate.hinge as Node3D).add_child(frame)
	var inner := KIT.flat(KIT.plain(), Vector2(0.322, 0.024), theme)
	inner.rotation.x = PI * 0.5
	inner.position = Vector3(0.12, 0.05, 0.0045)
	(plate.hinge as Node3D).add_child(inner)
	_hp_fill = KIT.flat(KIT.plain(), Vector2(0.322, 0.024), theme)
	_hp_fill.rotation.x = PI * 0.5
	_hp_fill.position = Vector3(0.12, 0.05, 0.0055)
	var fill_mat := _hp_fill.material_override as ShaderMaterial
	fill_mat.set_shader_parameter("paper_color", KIT.color(theme, "ink", KIT.INK))
	(plate.hinge as Node3D).add_child(_hp_fill)
	_hp = -1


func _standee(lettering: String, height: float, parent: Node3D) -> Node3D:
	var hinge := _figure(KIT.tex("standee_blank"), height, parent)
	var art := KIT.tex("standee_blank")
	var size := Vector2(height * float(art.get_width()) / float(art.get_height()), height) if art != null else Vector2(height * 0.68, height)
	var name_label := KIT.label(lettering, 96, 0.0022, theme, true, size.x * 0.78)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	KIT.fit(name_label, 96, size.x * 0.78, 36)
	name_label.position = Vector3(0, size.y * 0.5, 0.003)
	hinge.add_child(_accent_label(name_label))
	var note := KIT.label("not yet drawn", 34, 0.0016, theme, false)
	note.font = KIT.FONT_ITALIC
	note.position = Vector3(0, size.y * 0.72, 0.003)
	note.modulate = KIT.color(theme, "ink", KIT.INK).lerp(KIT.color(theme, "surface", KIT.PAPER), 0.35)
	hinge.add_child(note)
	return hinge


## A per-part knob from the theme's part_styles (paper/theme.tres), else the built-in default.
func _knob(key: String, fallback: Variant) -> Variant:
	if theme != null and theme.has_method("style"): return theme.call("style", kind, key, fallback)
	return fallback


func _visual_scene(part_type: String, key: String) -> PackedScene:
	if theme != null and theme.has_method("visual"):
		var res: Variant = theme.call("visual", part_type, key)
		if res is PackedScene: return res as PackedScene
	return null


## A model the part itself built (its `_visual` or `_model`), the newest one when an old one is
## still waiting to be freed; null when it has none.
func _part_model(holder_name: String) -> Node3D:
	var holder: Variant = part.get(holder_name)
	if not holder is Node3D: return null
	var children := (holder as Node3D).get_children()
	children.reverse()
	for child in children:
		if child is Node3D and not (child as Node).is_queued_for_deletion(): return child as Node3D
	return null


## The same 3D model the dungeon draws, rebuilt as a folded card model (KIT.papercraft) on a
## hinge at its foot, so it folds up from the page like every other piece. `xform` places the
## model in the part's space; a figure is equipped and idles.
func _paper_model(model: Node3D, parent: Node3D, xform: Transform3D, figure := false) -> Node3D:
	var hinge := Node3D.new()
	hinge.name = "PaperModel"
	model.transform = xform
	# scenery as a plain subtree, not an instance: a baked scene must keep its cleared material
	# overrides (figures keep theirs: a glb sets none, and its rig must stay an instance)
	if not figure: model.scene_file_path = ""
	# a copy of the part's own (hidden) model carries the hidden render layers: show it again
	for node in [model] + model.find_children("*", "VisualInstance3D", true, false):
		for meta in [HIDDEN_META, "scifi_hidden_layers"]:
			if not node.has_meta(meta): continue
			(node as VisualInstance3D).layers = int(node.get_meta(meta))
			node.remove_meta(meta)
	hinge.add_child(model)
	if figure: _model_anim = KIT.pose_figure(model, _bob_phase)
	_model_mats = KIT.papercraft(model, theme)
	var tint_text := str(part.get_meta("openui_props", {}).get("tint", "")).strip_edges()
	if not tint_text.is_empty():
		for i in range(1, _model_mats.size()): _model_mats[i].set_shader_parameter("tint", Color.from_string(tint_text, Color.WHITE).lerp(Color.WHITE, 0.35))
	_add_hinge(hinge, parent)
	return hinge


func _visual_texture(part_type: String, key: String) -> Texture2D:
	if theme != null and theme.has_method("visual"):
		var res: Variant = theme.call("visual", part_type, key)
		if res is Texture2D: return res as Texture2D
	return null


func _build_item(props: Dictionary) -> void:
	var model := str(props.get("model", props.get("name", ""))).strip_edges().to_lower()
	var art := _visual_texture("Item", model)
	var holder := Node3D.new()
	holder.name = "Ware"
	_root.add_child(holder)
	var height := float(_knob("height", 0.58))
	var ware := _part_model("_visual")
	if ware != null and _visual_scene("Item", model) != null:
		var at := part.global_transform.affine_inverse() * ware.global_transform if ware.is_inside_tree() else ware.transform
		# card wares print larger than the miniature they copy, so the shelf reads
		# (part_styles.Item.model_scale), but no wider than their mount (max_width)
		var copy := ware.duplicate() as Node3D
		var wide := (at.basis * KIT.model_box(copy).size).abs()
		var grow := minf(float(_knob("model_scale", 1.4)), float(_knob("max_width", 0.44)) / maxf(maxf(wide.x, wide.z), 0.01))
		at.basis = at.basis.scaled(Vector3.ONE * grow)
		_figure_hinge = _paper_model(copy, holder, at)
	elif art != null:
		# wide wares (a helm, a chest) keep to the mount instead of towering over the counter
		_figure_hinge = _figure(art, height, holder, float(_knob("max_width", 0.0)))
	else:
		_figure_hinge = _standee(KIT.humanize(model), height * 1.04, holder)
	var price := int(props.get("price", 0))
	var owned := bool(props.get("owned", false))
	var sub := "taken" if owned else ("%d gold" % price if price > 0 else "")
	var rarity := str(props.get("rarity", "")).strip_edges().to_lower()
	if not rarity.is_empty() and rarity != "common": sub = rarity if sub.is_empty() else "%s  ·  %s" % [sub, rarity]
	_nameplate(str(props.get("name", "Item")), float(_knob("plate_width", 0.44)), Vector3(0, 0, 0.14), _root, sub)
	# the ware and its plate stand on a printed mount card, so a piece in the middle of the
	# spread bridges the gutter instead of standing in the fold
	var mount := KIT.flat(KIT.tex("mount"), Vector2(float(_knob("plate_width", 0.44)) + 0.05, 0.32), theme, 0.003)
	mount.position.z = 0.045
	_root.add_child(mount)


## Scenery: a pop-up cut-out of the place that folds up from the page with everything else.
## The river is printed flat into the page instead. A key with no drawing gets the artist's
## "not yet drawn" card with the key lettered on it, never another piece's art.
func _build_prop(props: Dictionary) -> void:
	var key := str(props.get("key", "")).strip_edges().to_lower().replace(" ", "_").replace("-", "_")
	var shape: Dictionary = part.call("prop_shape") if part.has_method("prop_shape") else {"h": 1.0, "r": 0.4, "kind": "mid"}
	var art := _visual_texture("Prop", key)
	var holder := Node3D.new()
	holder.name = "Scenery"
	_root.add_child(holder)
	# scale_<key>: a few pieces read small as a flat cut-out (a statue on its plinth)
	var size_scale := float(_knob("height", 1.0)) * float(_knob("scale_" + key, 1.0))
	if str(shape.get("kind", "")) == "flat" and art != null:
		var ribbon := KIT.flat(art, Vector2(float(shape.get("length", 5.6)), float(shape.get("width", 0.7))), theme, 0.003)
		ribbon.name = "PrintedRiver"
		ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(ribbon)
	elif _visual_scene("Prop", key) != null and str(shape.get("kind", "")) != "flat":
		var piece := _visual_scene("Prop", key).instantiate() as Node3D
		_figure_hinge = _paper_model(piece, holder, Transform3D(Basis().scaled(Vector3.ONE * float(_knob("model_scale", 1.0))), Vector3.ZERO))
		if key != "bridge": _tufts(_figure_hinge, key, float(shape.get("r", 0.4)) * float(_knob("model_scale", 1.0)))
	elif art != null:
		var height := float(shape.get("h", 1.0)) * size_scale
		if str(shape.get("kind", "")) == "span":
			height = float(shape.get("length", 2.6)) * float(art.get_height()) / float(art.get_width())
		_figure_hinge = _figure(art, height, holder)
		_ground(holder, height * float(art.get_width()) / float(art.get_height()), height)
	else:
		_figure_hinge = _standee(KIT.humanize(key if not key.is_empty() else "unknown"), 1.0 * size_scale, holder)
	var text := PROP.label_words(str(props.get("label", "")))
	if not text.is_empty():
		# the place name on a small plate at its foot, drawn larger than a part's plate because
		# scenery stands at a smaller scale than the figures
		var plate_holder := Node3D.new()
		plate_holder.name = "PlaceName"
		plate_holder.scale = Vector3.ONE * float(_knob("plate_scale", 2.2))
		var depth := float(shape.get("width", 0.8)) * 0.5 if str(shape.get("kind", "")) in ["span", "flat"] else float(shape.get("r", 0.4))
		plate_holder.position = Vector3(0, 0, depth * 0.6 + 0.1)
		_root.add_child(plate_holder)
		_nameplate(text, float(_knob("plate_width", 0.5)), Vector3.ZERO, plate_holder)
		# a place name standing at the foot slides along the table, never up off it
		PROP.LABEL_DECLUTTER.register(plate_holder, "side", 1)


## Folded paper grass round the foot of a scenery model, so it stands in a place on the page:
## a few tufts of three green card blades, folded up with the piece and inked like it.
func _tufts(hinge: Node3D, key: String, radius: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var tufts := Node3D.new()
	tufts.name = "PaperGrass"
	var card := StandardMaterial3D.new()
	card.albedo_color = _knob("grass", Color("6f9a4a"))
	var count := 5
	for i in count:
		var angle := (float(i) + rng.randf_range(0.1, 0.6)) / float(count) * TAU
		var tuft := Node3D.new()
		tuft.position = Vector3(cos(angle), 0.0, sin(angle)) * radius * rng.randf_range(0.95, 1.2)
		tuft.rotation.y = rng.randf() * TAU
		tufts.add_child(tuft)
		for b in 3:
			var blade := MeshInstance3D.new()
			var prism := PrismMesh.new()
			prism.size = Vector3(0.09, rng.randf_range(0.2, 0.32), 0.01)
			blade.mesh = prism
			blade.material_override = card
			blade.position = Vector3((b - 1) * 0.05, prism.size.y * 0.5, 0.0)
			blade.rotation = Vector3(rng.randf_range(-0.2, 0.2), float(b) * 1.0, (b - 1) * 0.35)
			tuft.add_child(blade)
	KIT.papercraft(tufts, theme)
	hinge.add_child(tufts)


## Printed ground round the foot of a standing piece (a hatched shadow, grass, pebbles), so it
## stands in a place instead of on blank paper. Drawn by the theme, not part of the figure.
func _ground(holder: Node3D, width: float, height: float) -> void:
	var art := KIT.tex("prop_ground")
	if art == null: return
	var w := maxf(width * 1.5, height * 0.8)
	var patch := KIT.flat(art, Vector2(w, w * float(art.get_height()) / float(art.get_width())), theme, 0.0025)
	patch.name = "PrintedGround"
	patch.position.z = -w * 0.06
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(patch)


func _build_tag(props: Dictionary, parent: Node3D, at: Vector3) -> void:
	var built := KIT.sheet(KIT.tex("tag"), 0.17, theme, 0.004)
	var hinge: Node3D = built.hinge
	hinge.position = at
	var size: Vector2 = built.size
	var text := KIT.label(str(props.get("text", "")), 48, 0.0013, theme, true)
	KIT.fit(text, 48, size.x * 0.72, 22)
	text.position = Vector3(size.x * 0.06, size.y * 0.62, 0.003)
	hinge.add_child(text)
	var price_value: Variant = props.get("price", null)
	if price_value != null and int(price_value) > 0:
		var p := KIT.label("%d gold" % int(price_value), 44, 0.0013, theme, false)
		p.position = Vector3(size.x * 0.06, size.y * 0.3, 0.003)
		hinge.add_child(_accent_label(p))
	_add_hinge(hinge, parent)


func _build_card(props: Dictionary) -> void:
	var host := part.get("_card_root") as Node3D
	var parent := Node3D.new()
	parent.name = "PaperCard"
	_attach_external(parent, host)
	var built := KIT.sheet(KIT.tex("card_face"), float(_knob("height", 0.66)), theme, 0.006)
	var hinge: Node3D = built.hinge
	var size: Vector2 = built.size
	_add_hinge(hinge, parent)
	var icon_name := str(props.get("icon", ""))
	if not ["star", "moon", "sun", "eye", "key"].has(icon_name):
		icon_name = ["star", "moon", "sun", "eye", "key"][absi(str(props.get("label", "")).hash()) % 5]
	var icon := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.17, 0.17)
	icon.mesh = quad
	var icon_mat := KIT.material(KIT.tex("icon_" + icon_name), quad.size, theme)
	icon.material_override = icon_mat
	_accent_materials.append(icon_mat)
	icon.position = Vector3(0, size.y * 0.7, 0.002)
	hinge.add_child(icon)
	# title sits under the printed rule (0.44 h), one line when it fits, the hint below it
	var title := KIT.label(str(props.get("label", "")), 54, 0.0012, theme, true, size.x * 0.86)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	KIT.fit(title, 54, size.x * 0.86, 36)
	title.position = Vector3(0, size.y * 0.41, 0.003)
	hinge.add_child(title)
	var lines := 1 if title.font.get_string_size(title.text, HORIZONTAL_ALIGNMENT_CENTER, -1, title.font_size).x * title.pixel_size <= size.x * 0.86 else 2
	var hint := KIT.label(str(props.get("hint", "")), 32, 0.0011, theme, false, size.x * 0.8)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	hint.position = Vector3(0, size.y * 0.41 - lines * title.font_size * title.pixel_size * 1.25 - 0.012, 0.003)
	hinge.add_child(hint)


func _build_note(props: Dictionary) -> void:
	var built := KIT.sheet(KIT.tex("note_sheet"), float(_knob("height", 0.62)), theme, 0.005)
	var hinge: Node3D = built.hinge
	var size: Vector2 = built.size
	_add_hinge(hinge, _root)
	_root.add_child(KIT.tab(size.x * 0.8, 0.05, theme))
	var kicker := KIT.label(str(props.get("difficulty", "")).to_upper(), 30, 0.0011, theme, false)
	kicker.position = Vector3(0, size.y * 0.9, 0.003)
	hinge.add_child(kicker)
	# title between the kicker and the heavy printed rule (0.67 h)
	var title := KIT.label(str(props.get("title", "")), 56, 0.0012, theme, true, size.x * 0.86)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	KIT.fit(title, 56, size.x * 0.86, 38)
	title.position = Vector3(0, size.y * 0.775, 0.003)
	hinge.add_child(_accent_label(title))
	var body := KIT.label(str(props.get("body", "")), 36, 0.0011, theme, false, size.x * 0.8)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	body.position = Vector3(0, size.y * 0.62, 0.003)
	hinge.add_child(body)
	var reward := str(props.get("reward", ""))
	if not reward.is_empty():
		# a vermilion seal stamped in the corner: the only colour on the page
		var seal := MeshInstance3D.new()
		var disc := QuadMesh.new()
		disc.size = Vector2(0.13, 0.13)
		seal.mesh = disc
		var seal_mat := KIT.material(KIT.tex("coin"), disc.size, theme)
		seal_mat.set_shader_parameter("paper_color", KIT.color(theme, "accent", KIT.VERMILION))
		seal.material_override = seal_mat
		seal.position = Vector3(size.x * 0.3, size.y * 0.12, 0.004)
		hinge.add_child(seal)
		var r := KIT.label(reward, 40, 0.0012, theme, true)
		r.position = Vector3(-size.x * 0.08, size.y * 0.12, 0.003)
		hinge.add_child(r)


func _build_say(props: Dictionary) -> void:
	var rig := part.get("_rig") as Node3D
	var parent := Node3D.new()
	parent.name = "PaperBubble"
	_attach_external(parent, rig)
	var mesh := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 0.69)
	mesh.mesh = quad
	mesh.material_override = KIT.material(KIT.tex("bubble"), quad.size, theme)
	parent.add_child(mesh)
	var speaker := KIT.label(str(props.get("speaker", "")).to_upper(), 34, 0.0014, theme, false)
	speaker.position = Vector3(0, 0.2, 0.004)
	parent.add_child(_accent_label(speaker))
	var text := KIT.label(str(props.get("text", "")), 44, 0.0014, theme, true, 0.9)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.position = Vector3(0, 0.03, 0.004)
	parent.add_child(text)


func _build_coins(props: Dictionary) -> void:
	var amount := maxi(0, int(props.get("amount", 0)))
	var count := clampi(amount / 4, 3, 16)
	var coin_art := KIT.tex("coin")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(statement_id)
	var stacks := [Vector3(-0.08, 0, 0.0), Vector3(0.07, 0, 0.05), Vector3(0.0, 0, -0.08), Vector3(0.13, 0, -0.05)]
	for i in count:
		var hinge := Node3D.new()
		var base: Vector3 = stacks[i % stacks.size()]
		var level := i / stacks.size()
		hinge.position = base + Vector3(rng.randf_range(-0.008, 0.008), 0.004 + level * 0.009, rng.randf_range(-0.008, 0.008))
		var disc := KIT.flat(coin_art, Vector2(0.09, 0.09), theme, 0.0)
		disc.rotation.y = rng.randf() * TAU
		hinge.add_child(disc)
		_root.add_child(hinge)
	# a few coins stood on edge, folded up like the rest of the book
	for i in 2:
		var built := KIT.sheet(coin_art, 0.09, theme, 0.004)
		var hinge: Node3D = built.hinge
		hinge.position = Vector3(-0.17 + i * 0.32, 0, 0.06 - i * 0.1)
		hinge.rotation.y = rng.randf_range(-0.5, 0.5)
		_add_hinge(hinge)
	var label := KIT.label("%d gold" % amount, 46, 0.0014, theme, true)
	label.rotation.x = -PI * 0.5
	label.position = Vector3(0.04, 0.005, 0.2)
	_root.add_child(_accent_label(label))


func _build_dice(_props: Dictionary) -> void:
	var tray := KIT.flat(KIT.tex("tray"), Vector2(0.8, 0.64), theme, 0.004)
	_root.add_child(tray)
	# A pasted proof slip makes the contact with the page explicit at this camera angle.
	var slip := Node3D.new()
	slip.name = "RollSlip"
	slip.position = Vector3(-0.6, 0.0, 0.12)
	slip.rotation.y = 0.32
	_root.add_child(slip)
	slip.add_child(KIT.flat(KIT.tex("mount"), Vector2(0.32, 0.16), theme, 0.003))
	_roll_label = KIT.label("roll", 46, 0.0016, theme, true)
	_roll_label.rotation.x = -PI * 0.5
	_roll_label.position.y = 0.006
	slip.add_child(_roll_label)


func _build_map(props: Dictionary) -> void:
	var sheet := KIT.flat(KIT.tex("map_sheet"), Vector2(1.3, 0.9), theme, 0.004)
	(sheet.material_override as ShaderMaterial).set_shader_parameter("paper_color", KIT.color(theme, "paper_shadow", KIT.SHADOW_PAPER).lerp(KIT.color(theme, "surface", KIT.PAPER), 0.35))
	_root.add_child(sheet)
	_map_built_for = ""
	call_deferred("_dress_map_markers")


func _dress_map_markers() -> void:
	if part == null or _leaving: return
	var points: Dictionary = part.get("_node_points") if part.get("_node_points") is Dictionary else {}
	var markers: Dictionary = part.get("_node_markers") if part.get("_node_markers") is Dictionary else {}
	var props: Dictionary = part.get_meta("openui_props", {})
	var kinds := {}
	var names := {}
	for node_data in props.get("nodes", []):
		if node_data is Dictionary:
			kinds[str(node_data.get("id", ""))] = str(node_data.get("kind", "road")).to_lower()
			names[str(node_data.get("id", ""))] = str(node_data.get("name", node_data.get("id", "")))
	var i := 0
	for id in markers:
		var marker := markers[id] as Node3D
		if marker == null or not is_instance_valid(marker): continue
		if marker.has_node("PaperLandmark"): continue
		var holder := Node3D.new()
		holder.name = "PaperLandmark"
		_attach_external(holder, marker)
		var art := KIT.tex("land_" + _landmark_name(str(kinds.get(id, "road"))))
		var built := KIT.sheet(art, float(_knob("landmark_height", 0.27)), theme, 0.004, 0.34)
		var hinge: Node3D = built.hinge
		hinge.position = Vector3(0, 0, -0.01)
		holder.add_child(hinge)
		holder.add_child(KIT.tab((built.size as Vector2).x * 0.7, 0.03, theme))
		_hinges.append(hinge)
		if _folded_up:
			KIT.fold_up(self, hinge, 0.08 * i)
		else:
			hinge.rotation.x = -PI * 0.5
		var label := KIT.label(str(names.get(id, id)), int(_knob("label_size", 50)), 0.0013, theme, true)
		label.rotation.x = -PI * 0.5
		label.position = Vector3(0, 0.003, 0.07)
		holder.add_child(label)
		i += 1
	# dashed ink route between places, drawn on the sheet
	for edge in props.get("paths", []):
		if not edge is Array or edge.size() < 2: continue
		var a: Variant = points.get(str(edge[0]))
		var b: Variant = points.get(str(edge[1]))
		if not a is Vector3 or not b is Vector3: continue
		var start := a as Vector3
		var finish := b as Vector3
		var segment := finish - start
		var side := Vector3(-segment.z, 0, segment.x).normalized()
		var bend := side * (0.05 if (hash(str(edge[0]) + str(edge[1])) % 2) == 0 else -0.05)
		var steps := maxi(4, int(segment.length() / 0.045))
		for s in range(1, steps):
			var t := float(s) / float(steps)
			var pos := start.lerp(finish, t) + bend * sin(t * PI)
			if pos.distance_to(start) < 0.09 or pos.distance_to(finish) < 0.09: continue
			var nxt := start.lerp(finish, t + 0.5 / steps) + bend * sin((t + 0.5 / steps) * PI)
			var dash := KIT.flat(KIT.plain(), Vector2(0.024, 0.007), theme, 0.0)
			(dash.material_override as ShaderMaterial).set_shader_parameter("paper_color", KIT.color(theme, "ink", KIT.INK))
			dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dash.position = Vector3(pos.x, 0.0065, pos.z)
			dash.rotation.y = -atan2(nxt.z - pos.z, nxt.x - pos.x)
			_root.add_child(dash)
	# the player's piece rides the original figurine, so its hops come for free
	var figurine := part.get("_figurine") as Node3D
	if figurine != null and not figurine.has_node("PaperPawn"):
		var holder := Node3D.new()
		holder.name = "PaperPawn"
		_attach_external(holder, figurine)
		var built := KIT.sheet(KIT.tex("land_pawn"), 0.15, theme, 0.004)
		var hinge: Node3D = built.hinge
		holder.add_child(hinge)
		_hinges.append(hinge)
		var pawn_mat := (built.front as MeshInstance3D).material_override as ShaderMaterial
		_accent_materials.append(pawn_mat)
		if _folded_up: KIT.fold_up(self, hinge, 0.3)
		else: hinge.rotation.x = -PI * 0.5
	_apply_accent()


func _landmark_name(map_kind: String) -> String:
	match map_kind:
		"tree", "forest", "wood", "woods", "marsh", "swamp": return "tree"
		"tower", "keep", "castle", "fort": return "tower"
		"cave", "dungeon", "mine", "vault", "crypt": return "cave"
		"city", "town", "village", "camp", "inn": return "city"
		"river", "bridge", "ferry", "lake", "sea", "water", "port": return "river"
		"mountain", "hill", "peak", "pass": return "mountain"
	return "sign"


# ------------------------------------------------------------------ live state

func _update_live(props: Dictionary) -> void:
	match kind:
		"Enemy": _update_enemy(props)
		"Dice": _update_dice()


func _update_enemy(props: Dictionary) -> void:
	var max_hp := maxi(1, int(props.get("max_hp", props.get("hp", 1))))
	var hp := clampi(int(props.get("hp", max_hp)), 0, max_hp)
	if _hp_label != null: _hp_label.text = "%d / %d" % [hp, max_hp]
	if _hp_fill != null:
		var ratio := float(hp) / float(max_hp)
		_hp_fill.scale = Vector3(maxf(ratio, 0.001), 1, 1)
		_hp_fill.position.x = 0.12 - 0.322 * (1.0 - ratio) * 0.5
	if _hp >= 0 and hp < _hp and hp > 0: _flinch()
	if hp <= 0 and not _dead and _hp >= 0: _tear()
	elif hp <= 0 and _hp < 0: _dead = true
	_hp = hp


func _flinch() -> void:
	if _figure_hinge == null: return
	_flinching = true
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_figure_hinge, "rotation:z", 0.12, 0.06)
	tween.tween_property(_figure_hinge, "rotation:z", -0.08, 0.08)
	tween.tween_property(_figure_hinge, "rotation:z", 0.0, 0.12)
	tween.tween_callback(func() -> void: _flinching = false)


## Death: the pop-up tears down its seam and both halves fall back onto the page.
func _tear() -> void:
	_dead = true
	if _tear_pivots.size() < 2 and _model_mats.is_empty(): return
	var tween := create_tween().set_parallel(true)
	if _model_anim != null: _model_anim.pause()
	for i in _tear_pivots.size():
		var pivot := _tear_pivots[i]
		var sgn := 1.0 if i == 0 else -1.0
		tween.tween_property(pivot, "rotation:z", sgn * 0.42, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(pivot, "position:x", -sgn * 0.05, 0.22)
	if _figure_hinge != null:
		for child in _figure_hinge.get_children():
			if child is Label3D: tween.tween_property(child, "modulate:a", 0.0, 0.2)
		tween.tween_property(_figure_hinge, "rotation:x", -PI * 0.5 + 0.04, 0.5).set_delay(0.3).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	# the name is struck through in the accent ink
	if _plate_title != null and is_instance_valid(_plate_title):
		var width := _plate_title.font.get_string_size(_plate_title.text, HORIZONTAL_ALIGNMENT_CENTER, -1, _plate_title.font_size).x * _plate_title.pixel_size
		var strike := KIT.flat(KIT.plain(), Vector2(0.001, 0.012), theme)
		strike.rotation = Vector3(PI * 0.5, 0, 0.05)
		strike.position = _plate_title.position + Vector3(0, 0.0, 0.002)
		var mat := strike.material_override as ShaderMaterial
		mat.set_shader_parameter("paper_color", KIT.color(theme, "accent", KIT.VERMILION))
		_plate_title.get_parent().add_child(strike)
		tween.tween_property(strike.mesh, "size:x", width * 1.06, 0.25).set_delay(0.15)
		_plate_title.modulate = KIT.color(theme, "ink", KIT.INK).lerp(KIT.color(theme, "surface", KIT.PAPER), 0.45)
		_accent_labels.erase(_plate_title)


func _update_dice() -> void:
	if _roll_label == null: return
	var rolling := bool(part.get("_rolling")) if part.get("_rolling") != null else false
	var total := int(part.get("_last_total")) if part.get("_last_total") != null else -1
	var text := "…" if rolling else ("%d" % total if total > 0 else "roll")
	if _roll_label.text != text:
		_roll_label.text = text
		var accent := KIT.color(theme, "accent", KIT.VERMILION)
		_roll_label.modulate = accent if total > 0 and not rolling else KIT.color(theme, "ink", KIT.INK)
		_roll_label.font_size = 72 if total > 0 else 46


func _follow(delta: float) -> void:
	_stop_motion_sway()
	match kind:
		"Enemy", "Prop":
			# paper figures turn to the reader like the dungeon miniatures do, with a small skew;
			# scenery stands square to the page's view instead (parallel to the camera), so a
			# cut-out in a back corner reads as a flat pop-up, not a card seen edge-on; a printed
			# river lies in the page and never turns
			var cam := get_viewport().get_camera_3d()
			if cam != null and not _dead and _figure_hinge != null and not (kind == "Prop" and not _model_mats.is_empty()):
				var yaw: float
				if kind == "Prop":
					var back := part.global_basis.orthonormalized().inverse() * cam.global_basis.z
					yaw = atan2(back.x, back.z)
				else:
					var local := part.to_local(cam.global_position)
					yaw = atan2(local.x, local.z) + _yaw_offset
				_root.rotation.y = lerp_angle(_root.rotation.y, yaw, 1.0 - exp(-delta * 6.0))
		"Item":
			var visual := part.get("_visual") as Node3D
			if visual != null and bool(part.get("_lifted")):
				_root.global_position = visual.global_position
				_root.scale = visual.scale
				_root.visible = visual.visible
		"Dice":
			_update_dice()
			_seat_dice()


## The die is drawn larger than its physics body (numerals you can read from the camera) and
## dropped onto the paper tray instead of the hidden felt. Every frame, because it rolls.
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


## A paper figure never stands perfectly still: a sub-degree sway sampled at 12 fps,
## so it reads as stop-motion rather than a tween.
func _stop_motion_sway() -> void:
	if _figure_hinge == null or _dead or not _folded_up or _flinching or not _model_mats.is_empty(): return
	var t := floorf(Time.get_ticks_msec() / 83.0) * 0.083
	_figure_hinge.rotation.z = 0.012 * sin(t * 1.7 + _bob_phase) + 0.005 * sin(t * 4.3 + _bob_phase * 2.0)


func _find_view() -> Node:
	var node := get_parent()
	while node != null:
		if node is OpenUIWorldView: return node
		node = node.get_parent()
	return null
