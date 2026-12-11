extends SceneTree

## Prop (scenery) part, headless: parses and streams; renders in every bundled theme (dungeon
## miniature, paper cut-out, sci-fi hologram, ember borrowing the dungeon set); survives theme
## switches with its identity; falls back honestly for unknown keys; never acts when clicked;
## the scenery layout keeps it off the action, off a shop's wares and off dressing that asks for
## a keep-out; the inspector edits its key through a thumbnail
## grid; and a bake keeps readable Prop_<id> nodes.

const WORLD_BAKER := preload("res://addons/openui/world3d/openui_world_baker.gd")
const INSPECTOR := preload("res://addons/openui/world3d/openui_part_inspector.gd")
const PROP := preload("res://addons/openui/world3d/parts/prop.gd")
const LAYOUT := preload("res://addons/openui/world3d/openui_scenery_layout.gd")
const PROGRAM := """root = Area([bridge, river, tree, fog, bailiff, cutter])
bridge = Prop("bridge", "Toll Bridge", "scenery")
river = Prop("river")
tree = Prop("tree")
fog = Prop("moon_obelisk", "OddSpire")
bailiff = Enemy("Drowned Bailiff", "skeleton_mage", 12, 16, "", "enemy_floor", 1, 3)
cutter = Enemy("Reed Cutter", "skeleton_rogue", 7, 9, "", "enemy_floor", 1, 2)
"""

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_vocabulary()
	await _check_stream()
	var view := _make_view()
	var result := view.set_program(PROGRAM)
	_check(result.get("errors", []).is_empty(), "program did not parse: %s" % JSON.stringify(result.get("errors", [])))
	await process_frame
	await process_frame
	var bridge := view.statement_node("bridge")
	var fog := view.statement_node("fog")
	_check(bridge != null and fog != null, "props did not render")
	if bridge == null or fog == null:
		_finish()
		return
	_check(bridge.name == "Prop_bridge", "prop node is not readable: %s" % bridge.name)
	_check(bridge.interaction_label() == "", "scenery shows an interaction prompt")
	var saved_label = bridge._props.get("label", "")
	bridge._props["label"] = "StoneBridge"
	_check(bridge.prop_label() == "Stone Bridge", "CamelCase label not split: %s" % bridge.prop_label())
	bridge._props["label"] = saved_label
	var sent: Array = []
	view.action.connect(func(event: Dictionary) -> void: sent.append(event))
	bridge.activate()
	_check(sent.is_empty(), "clicking scenery messaged the model")
	_check_dungeon(bridge, fog)
	_check_layout(view)
	await _check_shop_layout()
	await _check_theme("paper", view, bridge, fog, "PaperSkin", "not yet drawn")
	await _check_theme("scifi", view, bridge, fog, "ScifiSkin", "NO MATCH")
	await _check_ember(view, bridge, fog)
	_check(view.set_theme("dungeon", false), "could not switch back to dungeon")
	await process_frame
	_check(view.statement_node("bridge") == bridge, "round trip rebuilt the prop")
	_check(bridge.get_node_or_null("PaperSkin") == null and bridge.get_node_or_null("ScifiSkin") == null, "skins stayed on the prop")
	await _check_inspector(view)
	await _check_bake(view)
	view.queue_free()
	_finish()


func _finish() -> void:
	print("prop smoke: %s (parse, stream, dungeon/paper/sci-fi/ember visuals, switch, unknown fallback, layout, inspector key grid, bake)" % ("OK" if _failure.is_empty() else "FAIL " + _failure))
	quit(0 if _failure.is_empty() else 1)


func _make_view() -> OpenUIWorldView:
	var view := OpenUIWorldView.new()
	view.interaction_enabled = false
	view.theme_switcher_enabled = false
	root.add_child(view)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 2.2, 2.6)
	camera.current = true
	view.add_child(camera)
	camera.look_at(Vector3(0, 0.6, 0.4))
	for spec in [["table", Vector3(-0.5, 0.64, 0.42), 1.36], ["enemy_floor", Vector3(0.2, 0.64, 0.3), 0.34], ["scenery", Vector3(0, 0.64, 0.5), 0.27]]:
		var marker := Marker3D.new()
		marker.position = spec[1]
		marker.scale = Vector3.ONE * float(spec[2])
		view.add_child(marker)
		view.register_anchor(str(spec[0]), marker)
	return view


func _check_vocabulary() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://addons/openui/library/world.spec.json"))
	_check(spec.components.has("Prop"), "Prop missing from world.spec.json")
	var prompt := FileAccess.get_file_as_string("res://addons/openui/library/world.prompt.txt")
	for key in PROP.KEYS:
		_check(prompt.contains(key), "prompt does not list scenery key %s" % key)
	for theme_id in ["dungeon", "paper", "scifi"]:
		var theme := load("res://addons/openui/world3d/themes/%s/theme.tres" % theme_id) as OpenUIWorldTheme
		var keys := theme.visual_keys("Prop")
		for key in PROP.KEYS:
			if theme_id == "scifi" and key == "river": continue  # drawn by the skin
			_check(keys.has(key), "%s theme has no Prop visual for %s" % [theme_id, key])
		_check(not theme.fallback_name("Prop").is_empty(), "%s theme has no Prop fallback" % theme_id)
	var ember := load("res://addons/openui/world3d/themes/ember/theme.tres") as OpenUIWorldTheme
	_check(str(ember.part_fallbacks.get("Prop", "")) == "dungeon", "ember should borrow the dungeon scenery")


## Streams the program a few characters at a time: props appear while streaming, keep their
## identity, and the finished stream matches set_program.
func _check_stream() -> void:
	var view := _make_view()
	var seen := {}
	var i := 0
	while i < PROGRAM.length():
		view.push(PROGRAM.substr(i, 7))
		i += 7
		var node := view.statement_node("bridge")
		if node != null:
			if seen.has("bridge"): _check(seen.bridge == node, "streaming rebuilt the bridge")
			seen["bridge"] = node
	view.end_stream()
	await process_frame
	_check(seen.has("bridge"), "bridge never appeared while streaming")
	_check(view.statement_node("river") != null and view.statement_node("fog") != null, "streamed props missing")
	view.queue_free()
	await process_frame


func _check_dungeon(bridge: Node3D, fog: Node3D) -> void:
	_check(not bridge.is_unknown() and bridge.get_node_or_null("Model/Scenery") != null, "dungeon bridge did not load its scenery")
	_check(fog.is_unknown(), "unknown key did not fall back")
	var text := _labels(fog)
	_check(text.contains("Odd Spire") and text.contains("unknown prop"), "unknown prop is not lettered honestly: %s" % text)
	_check(fog.get_node_or_null("Model/Scenery") == null, "unknown key borrowed another piece")


func _check_layout(view: OpenUIWorldView) -> void:
	var anchor := view._anchors.get("scenery") as Node3D
	var basis := anchor.global_basis.orthonormalized()
	var enemy_rects: Array[Rect2] = []
	for id in ["bailiff", "cutter"]:
		var rect: Variant = LAYOUT.footprint(view.statement_node(id), basis, anchor.global_position)
		if rect != null: enemy_rects.append(rect)
	_check(enemy_rects.size() == 2, "enemy footprints missing")
	for id in ["tree", "fog"]:
		var prop := view.statement_node(id)
		var at := anchor.global_basis.orthonormalized().inverse() * (prop.global_position - anchor.global_position)
		var spot := Vector2(at.x, at.z)
		var r := float(PROP.shape_of(prop.prop_key()).r) * 0.27
		for rect in enemy_rects:
			var nearest := Vector2(clampf(spot.x, rect.position.x, rect.end.x), clampf(spot.y, rect.position.y, rect.end.y))
			_check(spot.distance_to(nearest) >= r * 0.9, "%s stands on an enemy (%s vs %s)" % [id, spot, rect])
			var in_front := spot.y > rect.end.y and spot.x + r > rect.position.x and spot.x - r < rect.end.x
			_check(not in_front, "%s stands in front of an enemy" % id)
		_check(absf(spot.x) <= 4.25 * 0.27 + 0.001 and absf(spot.y) <= 1.75 * 0.27 + 0.001, "%s left the scenery extent" % id)
	var before := view.statement_node("tree").global_transform
	view._reposition_anchors()
	_check(view.statement_node("tree").global_transform.is_equal_approx(before), "laying out again moved a prop")


## A shop: no enemy, so the wares keep a clear margin; a dressing node in the keep-out group is
## treated as a part.
func _check_shop_layout() -> void:
	var view := _make_view()
	var guard := Marker3D.new()
	guard.add_to_group(LAYOUT.KEEPOUT_GROUP)
	guard.set_meta("openui_keepout", Vector2(0.18, 0.12))
	guard.set_meta("openui_keepout_reach", 0.2)
	view.add_child(guard)
	guard.global_position = view._anchors.scenery.global_position + Vector3(-0.3, 0.0, -0.2)
	var result := view.set_program("""root = Area([stall, crates, barrels, tent, blade, tonic, helm])
stall = Prop("tent", "Stall")
crates = Prop("crate")
barrels = Prop("barrel")
tent = Prop("banner")
blade = Item("Fen Blade", "sword", 60, "", "", false, "enemy_floor")
tonic = Item("Lamp Tonic", "potion", 25, "", "", false, "enemy_floor")
helm = Item("Helm", "helmet", 70, "", "", false, "enemy_floor")
""")
	_check(result.get("errors", []).is_empty(), "shop program did not parse")
	await process_frame
	await process_frame
	var anchor := view._anchors.get("scenery") as Node3D
	var basis := anchor.global_basis.orthonormalized()
	var wares := Rect2()
	for id in ["blade", "tonic", "helm"]:
		var rect: Variant = LAYOUT.footprint(view.statement_node(id), basis, anchor.global_position)
		if rect != null: wares = rect if wares.size == Vector2.ZERO else wares.merge(rect)
	var keepouts := LAYOUT.keepouts(anchor, basis, anchor.global_position)
	_check(keepouts.size() == 1, "keep-out marker not read")
	for id in ["stall", "crates", "barrels", "tent"]:
		var at := basis.inverse() * (view.statement_node(id).global_position - anchor.global_position)
		var spot := Vector2(at.x, at.z)
		var nearest := Vector2(clampf(spot.x, wares.position.x, wares.end.x), clampf(spot.y, wares.position.y, wares.end.y))
		_check(spot.distance_to(nearest) >= LAYOUT.WARES_CLEAR * 0.27, "%s crowds the wares (%s by %s)" % [id, spot, wares])
		for rect in keepouts: _check(not rect.has_point(spot), "%s stands on a keep-out (%s)" % [id, spot])
	view.queue_free()
	await process_frame


func _check_theme(theme_id: String, view: OpenUIWorldView, bridge: Node3D, fog: Node3D, skin_name: String, unknown_text: String) -> void:
	_check(view.set_theme(theme_id, false), "could not switch to %s" % theme_id)
	await process_frame
	await process_frame
	_check(view.statement_node("bridge") == bridge and view.statement_node("fog") == fog, "%s switch rebuilt props" % theme_id)
	var skin := bridge.get_node_or_null(skin_name)
	_check(skin != null, "%s skin missing on the bridge" % theme_id)
	if skin != null:
		var shown := 0
		for mesh in skin.find_children("*", "MeshInstance3D", true, false):
			if (mesh as MeshInstance3D).mesh != null and (mesh as MeshInstance3D).layers != 0: shown += 1
		_check(shown > 0, "%s bridge draws nothing" % theme_id)
	for mesh in bridge.get_node("Model").find_children("*", "MeshInstance3D", true, false):
		_check((mesh as MeshInstance3D).layers == 0, "%s left the dungeon bridge visible" % theme_id)
		break
	var fog_skin := fog.get_node_or_null(skin_name)
	var text := _labels(fog_skin) if fog_skin != null else ""
	_check(text.contains(unknown_text), "%s unknown prop is not marked (%s)" % [theme_id, text])
	_check(text.to_lower().contains("moon obelisk"), "%s unknown prop does not name its key (%s)" % [theme_id, text])
	_check(text.to_lower().contains("odd spire"), "%s place name keeps CamelCase (%s)" % [theme_id, text])
	var river_skin := view.statement_node("river").get_node_or_null(skin_name)
	_check(river_skin != null and not river_skin.find_children("*", "MeshInstance3D", true, false).is_empty(), "%s river draws nothing" % theme_id)


func _check_ember(view: OpenUIWorldView, bridge: Node3D, fog: Node3D) -> void:
	_check(view.set_theme("ember", false), "could not switch to ember")
	await process_frame
	await process_frame
	_check(view.statement_node("bridge") == bridge, "ember switch rebuilt the bridge")
	_check(bridge.get_node_or_null("PaperSkin") == null and bridge.get_node_or_null("ScifiSkin") == null, "a skin stayed on in ember")
	_check(not bridge.is_unknown() and bridge.get_node_or_null("Model/Scenery") != null, "ember did not borrow the dungeon bridge")
	var tinted := false
	for mesh in bridge.find_children("*", "MeshInstance3D", true, false):
		var m := mesh as MeshInstance3D
		if m.mesh == null: continue
		for i in m.mesh.get_surface_count():
			if m.get_surface_override_material(i) != null: tinted = true
	_check(tinted, "ember did not recolour the borrowed scenery")
	_check(fog.is_unknown() and _labels(fog).contains("unknown prop"), "ember unknown prop not marked")


func _check_inspector(view: OpenUIWorldView) -> void:
	var inspector = INSPECTOR.new()
	root.add_child(inspector)
	inspector.setup(view)
	inspector.open(view.statement_node("tree"))
	_check(inspector.is_open(), "inspector did not open on a prop")
	_check(inspector._field_widgets.has("label"), "Prop label field missing")
	_check(inspector._thumb_buttons.has("pine") and inspector._thumb_buttons.has("tree"), "Prop key grid missing")
	_check((inspector._thumb_buttons["tree"] as Button).button_pressed, "current key not selected in the grid")
	(inspector._thumb_buttons["pine"] as Button).pressed.emit()
	await process_frame
	_check(view.statement_text("tree").contains("Prop(\"pine\""), "grid did not write the key: %s" % view.statement_text("tree"))
	var tree := view.statement_node("tree")
	_check(tree != null and tree.prop_key() == "pine", "edited prop did not rebuild as pine")
	inspector._set_param("label", "Old Pine")
	_check(view.statement_text("tree").contains("\"Old Pine\""), "label edit missing: %s" % view.statement_text("tree"))
	view.set_theme("paper", false)
	await process_frame
	inspector.open(view.statement_node("tree"))
	_check(inspector._thumb_buttons.has("bridge"), "paper Prop grid missing")
	view.set_theme("dungeon", false)
	await process_frame
	inspector.queue_free()


func _check_bake(view: OpenUIWorldView) -> void:
	var path := "res://baked/prop_smoke.tscn"
	var baked_result := WORLD_BAKER.save_view_to_path(view, path)
	_check(baked_result.get("status", "") == "ok", "bake failed: %s" % JSON.stringify(baked_result))
	if baked_result.get("status", "") != "ok": return
	var baked := (load(str(baked_result.path)) as PackedScene).instantiate() as Node3D
	root.add_child(baked)
	await process_frame
	var names: Array[String] = []
	for node in baked.find_children("Prop_*", "Node3D", true, false): names.append(str(node.name))
	for id in ["bridge", "river", "tree", "fog"]:
		_check(names.has("Prop_%s" % id), "baked scene lacks Prop_%s (%s)" % [id, names])
	var bridge := baked.find_child("Prop_bridge", true, false)
	_check(bridge != null and bridge.get_script() == null, "baked prop kept its runtime script")
	_check(bridge != null and not bridge.find_children("*", "MeshInstance3D", true, false).is_empty(), "baked bridge has no meshes")
	baked.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(str(baked_result.path)))


func _labels(node: Node) -> String:
	var text := ""
	if node == null: return text
	for label in node.find_children("*", "Label3D", true, false): text += " " + (label as Label3D).text
	return text


func _check(ok: bool, message: String) -> void:
	if not ok and _failure.is_empty(): _failure = message
	if not ok: push_error(message)
