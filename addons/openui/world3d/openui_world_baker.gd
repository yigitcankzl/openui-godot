@tool
class_name OpenUIWorldBaker
extends RefCounted

const DUPLICATE_FLAGS := Node.DUPLICATE_SIGNALS | Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS
const PARTS_DIR := "res://addons/openui/world3d/parts/"
const ACTION_DOC := "Wire this action in your own gameplay code by reading the openui_action metadata."


## context: optional plain Node3D scenery (table, floor, lights) duplicated into the bake so the
## scene reads like the moment it was captured. Parts are baked with view-relative global transforms.
static func save_view_to_path(view: OpenUIWorldView, path: String, context: Array = []) -> Dictionary:
	if view == null:
		return {"status": "no_view"}
	var baked_root := build_root(view, context)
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
	var result := _save_packed_to_path(packed, path)
	if result.status == "ok" or not path.begins_with("res://"):
		return result
	# Exported games commonly mount res:// read-only. Keep the editor/dev-build path useful,
	# but make the same Bake button usable there by falling back only after the res:// write fails.
	var fallback := "user://baked/%s" % path.get_file()
	var fallback_result := _save_packed_to_path(packed, fallback)
	if fallback_result.status == "ok": fallback_result["fallback_from"] = path
	return fallback_result


static func _save_packed_to_path(packed: PackedScene, path: String) -> Dictionary:
	var base_dir := path.get_base_dir()
	var absolute_dir := ProjectSettings.globalize_path(base_dir)
	if not DirAccess.dir_exists_absolute(absolute_dir):
		var mkdir_error := DirAccess.make_dir_recursive_absolute(absolute_dir)
		if mkdir_error != OK:
			return {"status": "mkdir_failed", "code": mkdir_error, "path": path}
	var save_error := ResourceSaver.save(packed, path)
	if save_error != OK:
		return {"status": "save_failed", "code": save_error, "path": path}
	return {"status": "ok", "path": path}


static func save_view(view: OpenUIWorldView, scene_name: String, context: Array = []) -> Dictionary:
	var clean_name := scene_name.strip_edges().to_snake_case()
	if clean_name.is_empty():
		clean_name = "openui_world"
	var theme_id := str(view.current_theme().id if view != null and view.current_theme() != null else "dungeon").to_snake_case()
	if not clean_name.ends_with("_%s" % theme_id): clean_name += "_%s" % theme_id
	var dir_path := "res://baked"
	return save_view_to_path(view, "%s/%s.tscn" % [dir_path, clean_name], context)


static func build_root(view: OpenUIWorldView, context: Array = []) -> Node3D:
	var mount := view.get_node_or_null("OpenUIWorldContent") as Node3D
	if mount == null:
		return null
	var root := Node3D.new()
	root.name = "BakedWorld"
	root.set_meta("openui_baked_mode", "world_snapshot")
	root.set_meta("openui_baked_note", ACTION_DOC)
	root.set_meta("openui_baked_program", view.program_text())
	var count := 0
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	root.add_child(scenery)
	var sources := context.duplicate()
	# A world snapshot should be runnable when opened directly. Hosts commonly keep these
	# outside bake_context() because they are not part of the gameplay scene itself.
	var host := view.get_parent()
	if host != null:
		for candidate in host.get_children():
			if candidate is Camera3D or candidate is WorldEnvironment:
				if not sources.has(candidate): sources.append(candidate)
	for source in sources:
		if not is_instance_valid(source) or not source is Node3D:
			continue
		var copy := (source as Node3D).duplicate(DUPLICATE_FLAGS) as Node3D
		if copy == null:
			continue
		_freeze_baked_theme_behaviour(copy)
		scenery.add_child(copy)
		copy.transform = view.global_transform.affine_inverse() * (source as Node3D).global_transform
	for child in mount.get_children():
		if not child is Node3D:
			continue
		if not (child as Node3D).has_meta("openui_managed"):
			continue
		var clone := _clone_part(child as Node3D)
		if clone == null:
			continue
		root.add_child(clone)
		clone.transform = view.global_transform.affine_inverse() * (child as Node3D).global_transform
		count += 1
	if count <= 0:
		root.free()
		return null
	if scenery.get_child_count() == 0:
		root.remove_child(scenery)
		scenery.free()
	return root


static func _clone_part(source: Node3D) -> Node3D:
	var clone := source.duplicate(DUPLICATE_FLAGS) as Node3D
	if clone == null:
		return null
	# A world bake is a visual snapshot. Keep the fully rendered subtree exactly as it
	# appeared in the live view, then detach the @tool part script so _ready() cannot
	# rebuild dungeon geometry over a serialized paper/scifi skin when the PackedScene
	# is loaded again. This also preserves hidden originals with layers=0.
	_freeze_baked_part(clone)
	_apply_action_metadata_recursive(clone)
	return clone


## Parts normally rebuild their child meshes, labels and interaction nodes from exports in
## _ready(). A bake must instead load as the already-rendered scene, including themed skin
## resources and the render-layer visibility used to hide the original look.
static func _freeze_baked_part(node: Node3D) -> void:
	var script := node.get_script() as Script
	if script != null and script.resource_path.begins_with(PARTS_DIR):
		node.set_script(null)
		node.set_meta("openui_baked_static", true)
	for child in node.get_children():
		if child is Node3D and (child as Node3D).has_meta("openui_managed"):
			_freeze_baked_part(child as Node3D)
		else:
			_freeze_baked_theme_behaviour(child)


static func _is_theme_skin(node: Node) -> bool:
	return node.has_meta("openui_theme_skip") or node.is_in_group("paper_skin") or node.is_in_group("scifi_skin")


static func _freeze_baked_theme_behaviour(node: Node) -> void:
	var script := node.get_script() as Script
	if script != null and (script.resource_path.ends_with("paper_skin.gd") or script.resource_path.ends_with("scifi_skin.gd") or script.resource_path.ends_with("paper_stage.gd") or script.resource_path.ends_with("scifi_stage.gd")):
		node.set_script(null)
	for child in node.get_children():
		_freeze_baked_theme_behaviour(child)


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
		# Keep imported models (glb/gltf instances) as scene references instead of inlining their meshes.
		if not (child as Node).scene_file_path.is_empty():
			continue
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
