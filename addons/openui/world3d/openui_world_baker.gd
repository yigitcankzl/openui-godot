@tool
class_name OpenUIWorldBaker
extends RefCounted

const DUPLICATE_FLAGS := Node.DUPLICATE_SIGNALS | Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS
const ACTION_DOC := "Wire this action in your own gameplay code by reading the openui_action metadata."


static func save_view_to_path(view: OpenUIWorldView, path: String) -> Dictionary:
	if view == null:
		return {"status": "no_view"}
	var baked_root := build_root(view)
	if baked_root == null:
		return {"status": "no_content"}
	baked_root.unique_name_in_owner = false
	_dedupe_child_names_recursive(baked_root)
	_set_owner_recursive(baked_root, baked_root)
	var packed := PackedScene.new()
	var pack_error := packed.pack(baked_root)
	baked_root.free()
	if pack_error != OK:
		return {"status": "pack_failed", "code": pack_error}
	var base_dir := path.get_base_dir()
	var absolute_dir := ProjectSettings.globalize_path(base_dir)
	if not DirAccess.dir_exists_absolute(absolute_dir):
		var mkdir_error := DirAccess.make_dir_recursive_absolute(absolute_dir)
		if mkdir_error != OK:
			return {"status": "mkdir_failed", "code": mkdir_error}
	var save_error := ResourceSaver.save(packed, path)
	if save_error != OK:
		return {"status": "save_failed", "code": save_error}
	return {"status": "ok", "path": path}


static func save_view(view: OpenUIWorldView, scene_name: String) -> Dictionary:
	var clean_name := scene_name.strip_edges().to_snake_case()
	if clean_name.is_empty():
		clean_name = "openui_world"
	var dir_path := "res://baked"
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir_path)):
		var mkdir_error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
		if mkdir_error != OK:
			return {"status": "mkdir_failed", "code": mkdir_error}
	return save_view_to_path(view, "%s/%s.tscn" % [dir_path, clean_name])


static func build_root(view: OpenUIWorldView) -> Node3D:
	var mount := view.get_node_or_null("OpenUIWorldContent") as Node3D
	if mount == null:
		return null
	var root := Node3D.new()
	root.name = "BakedWorld"
	root.set_meta("openui_baked_mode", "world_snapshot")
	root.set_meta("openui_baked_note", ACTION_DOC)
	var count := 0
	for child in mount.get_children():
		if not child is Node3D:
			continue
		if not (child as Node3D).has_meta("openui_managed"):
			continue
		var clone := _clone_part(child as Node3D)
		if clone == null:
			continue
		root.add_child(clone)
		count += 1
	if count <= 0:
		root.free()
		return null
	return root


static func _clone_part(source: Node3D) -> Node3D:
	var clone := source.duplicate(DUPLICATE_FLAGS) as Node3D
	if clone == null:
		return null
	_apply_action_metadata_recursive(clone)
	return clone


static func _apply_action_metadata_recursive(node: Node) -> void:
	if node.has_meta("openui_props"):
		var props: Variant = node.get_meta("openui_props")
		if props is Dictionary and props.has("action"):
			node.set_meta("openui_action", props.action)
			node.set_meta("openui_action_doc", ACTION_DOC)
	for child in node.get_children():
		_apply_action_metadata_recursive(child)


static func _set_owner_recursive(node: Node, owner: Node) -> void:
	for child in node.get_children():
		(child as Node).owner = owner
		_set_owner_recursive(child, owner)


static func _dedupe_child_names_recursive(node: Node) -> void:
	var used := {}
	for child in node.get_children():
		var current := str((child as Node).name)
		var base := current if not current.is_empty() else "Node"
		var unique := base
		var suffix := 2
		while used.has(unique):
			unique = "%s_%d" % [base, suffix]
			suffix += 1
		used[unique] = true
		(child as Node).name = unique
		(child as Node).unique_name_in_owner = false
		_dedupe_child_names_recursive(child)
