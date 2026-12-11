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
	_clean_names_recursive(baked_root)
	_dedupe_child_names_recursive(baked_root)
	_set_owner_recursive(baked_root, baked_root)
	_autoplay_idle_animations(baked_root)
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
	var theme_id := str(view.current_theme().id) if view.current_theme() != null else ""
	var sources := context.duplicate()
	# A world snapshot should be runnable when opened directly. Hosts commonly keep these
	# outside bake_context() because they are not part of the gameplay scene itself.
	var host := view.get_parent()
	if host != null:
		for candidate in host.get_children():
			if candidate is Camera3D or candidate is WorldEnvironment or _stage_theme(candidate) == theme_id and not theme_id.is_empty():
				if not sources.has(candidate): sources.append(candidate)
	var lights := Node3D.new()
	lights.name = "Lights"
	scenery.add_child(lights)
	for source in sources:
		if not is_instance_valid(source) or not source is Node3D:
			continue
		# Only the active theme's stage is part of the snapshot; other themes leave empty shells behind.
		var stage_theme := _stage_theme(source)
		if not stage_theme.is_empty() and stage_theme != theme_id:
			continue
		var copy := (source as Node3D).duplicate(DUPLICATE_FLAGS) as Node3D
		if copy == null:
			continue
		_freeze_baked_theme_behaviour(copy)
		if not stage_theme.is_empty():
			copy.name = "Stage"
		elif copy is Camera3D:
			copy.name = "Camera"
		_strip_unsupported_camera_attributes(copy)
		(lights if copy is Light3D else scenery).add_child(copy)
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
	if lights.get_child_count() == 0:
		scenery.remove_child(lights)
		lights.free()
	_replace_runtime_resources(root, theme_id)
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
	if script != null and (script.resource_path.ends_with("paper_skin.gd") or script.resource_path.ends_with("scifi_skin.gd") or script.resource_path.ends_with("paper_stage.gd") or script.resource_path.ends_with("scifi_stage.gd") or script.resource_path.ends_with("dungeon_stage.gd")):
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
			_keep_hidden_layers(child, owner)
			continue
		_set_owner_recursive(child, owner)


## A theme skin that draws its own look hides the model's meshes by render layers. Inside an
## instanced model those are overrides, which a PackedScene only stores for an editable
## instance whose nodes still belong to their sub-scene (duplicate() leaves them unowned).
static func _keep_hidden_layers(instance: Node, owner: Node) -> void:
	var hidden := false
	for visual in instance.find_children("*", "VisualInstance3D", true, false):
		if (visual as VisualInstance3D).layers == 0: hidden = true
	if not hidden: return
	owner.set_editable_instance(instance, true)
	_own_by_sub_scene(instance, owner)


## Gives the nodes a sub-scene file defines back to that sub-scene, recursing into nested
## instances; nodes added at run time stay unowned and out of the bake, as before.
static func _own_by_sub_scene(scene_root: Node, owner: Node) -> void:
	var packed := load(scene_root.scene_file_path) as PackedScene
	if packed == null: return
	var state := packed.get_state()
	for i in state.get_node_count():
		var path := state.get_node_path(i)
		if str(path) == ".": continue
		var node := scene_root.get_node_or_null(path)
		if node == null or node.owner != null: continue
		node.owner = scene_root
		if not node.scene_file_path.is_empty():
			owner.set_editable_instance(node, true)
			_own_by_sub_scene(node, owner)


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


## "paper" / "scifi" / "dungeon" when the node is one of the theme stage nodes (PaperStage,
## ScifiStage, DungeonStage), else "".
static func _stage_theme(node: Node) -> String:
	var node_name := str(node.name)
	if node_name == "PaperStage": return "paper"
	if node_name == "ScifiStage": return "scifi"
	if node_name == "DungeonStage": return "dungeon"
	var script := node.get_script() as Script
	if script != null:
		if script.resource_path.ends_with("paper_stage.gd"): return "paper"
		if script.resource_path.ends_with("scifi_stage.gd"): return "scifi"
		if script.resource_path.ends_with("dungeon_stage.gd"): return "dungeon"
	return ""


## DoF blur is Forward+/Mobile only; keeping the attributes resource makes every Compatibility run
## print a renderer warning even when blur is off, so drop unused attributes (and DoF in Compatibility).
static func _strip_unsupported_camera_attributes(node: Node) -> void:
	var compat := str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")) == "gl_compatibility"
	if node is Camera3D:
		var cam := node as Camera3D
		if _dof_unusable(cam.attributes, compat): cam.attributes = null
	if node is WorldEnvironment:
		var we := node as WorldEnvironment
		if we.camera_attributes != null and _dof_unusable(we.camera_attributes, compat): we.camera_attributes = null
		if we.environment != null and we.environment.camera_attributes != null and _dof_unusable(we.environment.camera_attributes, compat):
			we.environment = we.environment.duplicate()
			we.environment.camera_attributes = null
	for child in node.get_children():
		_strip_unsupported_camera_attributes(child)


static func _dof_unusable(attrs: CameraAttributes, compat: bool) -> bool:
	if attrs == null: return false
	if compat: return true
	if attrs is CameraAttributesPractical:
		return not (attrs.dof_blur_far_enabled or attrs.dof_blur_near_enabled)
	return false


## Parts keep the OpenUIWorldTheme resource in node metadata. A bake must load without OpenUI
## scripts, so store the theme id as plain text instead.
static func _replace_runtime_resources(node: Node, theme_id: String) -> void:
	for key in node.get_meta_list():
		var value: Variant = node.get_meta(key)
		if value is Resource:
			var script := (value as Resource).get_script() as Script
			if script != null and script.resource_path.begins_with("res://addons/openui/"):
				node.set_meta(key, str(value.get("id")) if value.get("id") != null else theme_id)
	for child in node.get_children():
		_replace_runtime_resources(child, theme_id)


const IDLE_NAMES := ["Idle_Combat", "Idle", "2H_Melee_Idle", "Unarmed_Idle"]


## Frozen rigs would stay in bind pose (T-pose). A sibling AnimationPlayer owns a looping copy of the
## idle clip and autoplays it. The model's own player is left untouched: editing it would inline its whole
## clip library (tens of MB) into the .tscn.
static func _autoplay_idle_animations(node: Node) -> void:
	for child in node.get_children():
		if child is AnimationPlayer and child.name != &"IdleLoop" and (child as AnimationPlayer).autoplay.is_empty():
			var source := child as AnimationPlayer
			var idle := _find_idle(source)
			if not idle.is_empty():
				var clip := source.get_animation(idle).duplicate() as Animation
				clip.loop_mode = Animation.LOOP_LINEAR
				var lib := AnimationLibrary.new()
				lib.add_animation(&"idle", clip)
				var looper := AnimationPlayer.new()
				looper.name = "IdleLoop"
				looper.root_node = source.root_node
				looper.add_animation_library(&"", lib)
				looper.autoplay = "idle"
				node.add_child(looper)
				looper.owner = _owner_root(node)
		_autoplay_idle_animations(child)


static func _owner_root(node: Node) -> Node:
	var current := node
	while current.get_parent() != null: current = current.get_parent()
	return current


static func _find_idle(player: AnimationPlayer) -> String:
	for candidate in IDLE_NAMES:
		if player.has_animation(candidate): return candidate
	for anim_name in player.get_animation_list():
		if str(anim_name).to_lower().contains("idle"): return str(anim_name)
	return ""


static func _is_generated_name(node: Node) -> bool:
	var node_name := str(node.name)
	return node_name.begins_with("_") or node_name.begins_with("@") or node_name.contains("@") or node_name == node.get_class()


static func _clean_names_recursive(node: Node) -> void:
	for child in node.get_children():
		if _is_generated_name(child):
			child.name = _friendly_name(child)
		# Imported models stay scene references, their inner names are not ours to rewrite.
		if (child as Node).scene_file_path.is_empty():
			_clean_names_recursive(child)


static func _friendly_name(node: Node) -> String:
	if node is Camera3D: return "Camera"
	if node is WorldEnvironment: return "Environment"
	if node is DirectionalLight3D: return "Sun"
	if node is Light3D: return "Light"
	if node is Label3D:
		var words := str((node as Label3D).text).to_lower().strip_edges().replace("\n", " ")
		var slug := ""
		for ch in words:
			slug += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
		slug = slug.substr(0, 14).strip_edges()
		while slug.contains("__"): slug = slug.replace("__", "_")
		slug = slug.trim_prefix("_").trim_suffix("_")
		return "Label_%s" % slug if not slug.is_empty() else "Label"
	if node is Sprite3D: return "Sprite"
	if node is GPUParticles3D or node is CPUParticles3D: return "Particles"
	if node is Area3D: return "Hitbox"
	if node is CollisionShape3D: return "Shape"
	if node is StaticBody3D or node is RigidBody3D: return "Body"
	if node is AudioStreamPlayer3D: return "Sound"
	if node is MeshInstance3D:
		var mesh := (node as MeshInstance3D).mesh
		if node.get_parent() != null and str(node.get_parent().name) == "Nameplate" and node.get_index() == 0: return "Plate"
		if mesh == null: return "Mesh"
		var texture_name := _material_texture_name(node as MeshInstance3D)
		if not texture_name.is_empty(): return texture_name
		if not mesh.resource_name.is_empty(): return mesh.resource_name.validate_node_name()
		var kind := mesh.get_class().trim_suffix("Mesh")
		return kind if not kind.is_empty() and kind != "Array" else "Mesh"
	if node is Node3D:
		var is_enemy: bool = node.get_parent() != null and node.get_parent().get_meta("openui_type", "") == "Enemy"
		for child in node.get_children():
			if is_enemy and child is Label3D: return "Nameplate"
			if not (child as Node).scene_file_path.is_empty(): return "Rig"
		for child in node.get_children():
			for grandchild in child.get_children():
				if not (grandchild as Node).scene_file_path.is_empty(): return "Model"
		# Standee wrappers around the cut-out lettering: Model > Figure > Standee.
		var lettering_depth := _depth_of(node, "StandeeLettering")
		if lettering_depth > 0: return ["Standee", "Figure", "Model"][mini(lettering_depth, 3) - 1]
		return "Group"
	return str(node.get_class())


static func _depth_of(node: Node, wanted: String, depth := 1) -> int:
	for child in node.get_children():
		if str(child.name) == wanted: return depth
		var deeper := _depth_of(child, wanted, depth + 1) if depth < 3 else 0
		if deeper > 0: return deeper
	return 0


## "oak_wood_planks_diff_1k.jpg" -> "OakWoodPlanks"; empty when the mesh has no named texture.
static func _material_texture_name(mesh_instance: MeshInstance3D) -> String:
	var mat: Material = mesh_instance.material_override
	if mat == null and mesh_instance.mesh != null and mesh_instance.mesh.get_surface_count() > 0:
		mat = mesh_instance.mesh.surface_get_material(0)
	if not mat is BaseMaterial3D or (mat as BaseMaterial3D).albedo_texture == null: return ""
	var file := (mat as BaseMaterial3D).albedo_texture.resource_path.get_file().get_basename()
	for suffix in ["_diff_1k", "_diff", "_albedo", "_color", "_basecolor"]:
		file = file.trim_suffix(suffix)
	return file.to_pascal_case().validate_node_name() if not file.is_empty() else ""
