@tool
class_name OpenUISceneBaker
extends RefCounted

const SNAPSHOT_DUPLICATE_FLAGS := Node.DUPLICATE_GROUPS
const META_KEYS_TO_DROP := ["openui_key", "openui_form_name", "openui_managed"]
const LIVE_VIEW_SCRIPT := preload("res://addons/openui/runtime/openui_live_view.gd")


static func save_view_to_path(view: OpenUIView, path: String, keep_live := false) -> Dictionary:
	if view == null: return {"status": "no_view"}
	var baked_root := build_root(view, keep_live)
	if baked_root == null: return {"status": "no_content"}
	_set_owner_recursive(baked_root, baked_root)
	var scene := PackedScene.new()
	var pack_error := scene.pack(baked_root)
	baked_root.free()
	if pack_error != OK: return {"status": "pack_failed", "code": pack_error}
	var save_error := ResourceSaver.save(scene, path)
	if save_error != OK: return {"status": "save_failed", "code": save_error}
	return {"status": "ok", "path": path, "keep_live": keep_live}


static func build_root(view: OpenUIView, keep_live := false) -> Control:
	return _build_live(view) if keep_live else _build_snapshot(view)


static func _build_live(view: OpenUIView) -> Control:
	var live := LIVE_VIEW_SCRIPT.new() as Control
	if live == null: return null
	live.name = "OpenUILive"
	live.set("theme_preset", view.theme_preset)
	live.set("reveal_pacing", view.reveal_pacing)
	live.set("reduced_motion", view.reduced_motion)
	live.set("animate_changes", view.animate_changes)
	live.set("scroll_overflow", view.scroll_overflow)
	live.set("openui_program", view.program_text())
	return live


static func _build_snapshot(view: OpenUIView) -> Control:
	var source_root := _find_snapshot_root(view)
	if source_root == null: return null
	var baked_root := source_root.duplicate(SNAPSHOT_DUPLICATE_FLAGS) as Control
	if baked_root == null: return null
	baked_root = _normalize_layout_tree(source_root, baked_root)
	_prune_transient_nodes(baked_root)
	_set_root_full_rect(baked_root)
	if view.theme != null: baked_root.theme = (view.theme as Theme).duplicate(true)
	baked_root.set_meta("openui_baked_mode", "snapshot")
	baked_root.set_meta("openui_baked_program", view.program_text())
	var used_names := {}
	_apply_metadata(source_root, baked_root, used_names)
	return baked_root


static func _find_snapshot_root(view: OpenUIView) -> Control:
	var scroll := view.find_child("OpenUIScroll", true, false)
	if scroll is Control: return scroll as Control
	var content := view.find_child("OpenUIContent", true, false)
	if content is Control: return content as Control
	return _find_render_root(view)


static func _find_render_root(view: OpenUIView) -> Control:
	var top_managed: Array[Control] = []
	for candidate in view.find_children("*", "Control", true, false):
		if not (candidate as Node).has_meta("openui_managed"): continue
		var parent := (candidate as Node).get_parent()
		if parent == null or not parent.has_meta("openui_managed"): top_managed.append(candidate as Control)
	if top_managed.is_empty(): return null
	if top_managed.size() == 1: return top_managed[0]
	var shared_parent := top_managed[0].get_parent()
	for candidate in top_managed:
		if candidate.get_parent() != shared_parent: return top_managed[0]
	return shared_parent as Control if shared_parent is Control else top_managed[0]


static func _apply_metadata(source: Control, baked: Control, used_names: Dictionary) -> void:
	for key in META_KEYS_TO_DROP:
		if baked.has_meta(key): baked.remove_meta(key)
	var statement_id := str(source.get_meta("openui_statement_id", ""))
	var openui_key := str(source.get_meta("openui_key", ""))
	var target_name := statement_id if not statement_id.is_empty() else openui_key
	if not target_name.is_empty(): baked.name = _unique_name(target_name.validate_node_name(), used_names)
	if not statement_id.is_empty():
		baked.set_meta("openui_statement_id", statement_id)
		baked.set_meta("openui_baked_statement_id", statement_id)
	if not openui_key.is_empty(): baked.set_meta("openui_baked_key", openui_key)
	var openui_type := str(source.get_meta("openui_type", ""))
	if not openui_type.is_empty(): baked.set_meta("openui_baked_type", openui_type)
	var props: Variant = source.get_meta("openui_props", {})
	if props is Dictionary:
		var bindings := {}
		_collect_bindings(props, bindings)
		if not bindings.is_empty():
			var names := bindings.keys()
			names.sort()
			baked.set_meta("openui_baked_bindings", names)
		if props.has("action"): baked.set_meta("openui_baked_action", props.action)
	var child_count := mini(source.get_child_count(), baked.get_child_count())
	for i in child_count:
		var source_child := source.get_child(i)
		var baked_child := baked.get_child(i)
		if source_child is Control and baked_child is Control:
			_apply_metadata(source_child as Control, baked_child as Control, used_names)


static func _set_root_full_rect(root: Control) -> void:
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 0.0
	root.offset_top = 0.0
	root.offset_right = 0.0
	root.offset_bottom = 0.0
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL


static func _normalize_layout_tree(source: Control, baked: Control) -> Control:
	var normalized := _normalize_layout_node(source, baked)
	var child_count := mini(source.get_child_count(), normalized.get_child_count())
	for i in child_count:
		var source_child := source.get_child(i)
		var baked_child := normalized.get_child(i)
		if source_child is Control and baked_child is Control:
			_normalize_layout_tree(source_child as Control, baked_child as Control)
	return normalized


static func _normalize_layout_node(source: Control, baked: Control) -> Control:
	var openui_type := str(source.get_meta("openui_type", ""))
	var replacement: Control
	match openui_type:
		"Col", "Form", "Stack": replacement = VBoxContainer.new()
		"Row": replacement = HBoxContainer.new()
		"Box":
			var vertical := bool(source.get("vertical")) if _has_property(source, "vertical") else true
			replacement = VBoxContainer.new() if vertical else HBoxContainer.new()
		_: return baked
	var normalized := _replace_control_node(baked, replacement)
	if normalized is BoxContainer and _has_property(source, "separation"):
		(normalized as BoxContainer).add_theme_constant_override("separation", int(roundf(float(source.get("separation")))))
	return normalized


static func _replace_control_node(original: Control, replacement: Control) -> Control:
	_copy_stored_properties(original, replacement)
	for meta_key in original.get_meta_list():
		replacement.set_meta(meta_key, original.get_meta(meta_key))
	while original.get_child_count() > 0:
		var child := original.get_child(0)
		child.reparent(replacement)
	var parent := original.get_parent()
	if parent != null:
		var child_index := original.get_index()
		parent.add_child(replacement)
		parent.move_child(replacement, child_index)
	original.free()
	return replacement


static func _copy_stored_properties(source: Object, target: Object) -> void:
	for entry in source.get_property_list():
		var usage := int(entry.usage)
		if usage & PROPERTY_USAGE_STORAGE == 0: continue
		var property_name := str(entry.name)
		if property_name == "script": continue
		if not _has_property(target, property_name): continue
		target.set(property_name, source.get(property_name))


static func _has_property(object: Object, name: String) -> bool:
	for entry in object.get_property_list():
		if str(entry.name) == name: return true
	return false


static func _prune_transient_nodes(node: Node) -> void:
	for index in range(node.get_child_count() - 1, -1, -1):
		var child := node.get_child(index)
		_prune_transient_nodes(child)
		if _should_drop_node(child): child.free()


static func _should_drop_node(node: Node) -> bool:
	if str(node.name).begins_with("QueryRefresh_"): return true
	if node is Timer: return true
	if node is CanvasItem:
		var canvas := node as CanvasItem
		if canvas.visible: return false
		if node.has_meta("openui_statement_id"): return false
		if node.has_meta("openui_type"): return false
		if node.get_child_count() > 0: return false
		return true
	return false


static func _unique_name(raw_name: String, used_names: Dictionary) -> String:
	var base := raw_name if not raw_name.is_empty() else "node"
	var name := base
	var suffix := 2
	while used_names.has(name):
		name = "%s_%d" % [base, suffix]
		suffix += 1
	used_names[name] = true
	return name


static func _collect_bindings(value: Variant, out: Dictionary) -> void:
	if value is Dictionary:
		if value.has("$binding"):
			out[str(value["$binding"])] = true
			return
		for nested in value.values(): _collect_bindings(nested, out)
	elif value is Array:
		for nested in value: _collect_bindings(nested, out)


static func _set_owner_recursive(node: Node, owner: Node) -> void:
	for child in node.get_children():
		(child as Node).owner = owner
		_set_owner_recursive(child, owner)
