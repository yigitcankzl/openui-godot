extends SceneTree

const WORLD_BAKER := preload("res://addons/openui/world3d/openui_world_baker.gd")
const EPSILON := 0.05
const CASES := [
	{"name": "adventure_ambush", "recording": "res://examples/adventure/recordings/beat-2.oui"},
	{"name": "brom_wares", "recording": "res://examples/tavern_3d/recordings/brom_world_weapons.oui"},
]

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for bake_case in CASES:
		await _run_case(bake_case)
	if _failure.is_empty():
		print("world bake: OK")
		quit(0)
	else:
		print("world bake: FAIL " + _failure)
		quit(1)


func _run_case(bake_case: Dictionary) -> void:
	var recording_path := str(bake_case.get("recording", ""))
	var source := FileAccess.get_file_as_string(recording_path)
	_check(not source.is_empty(), "recording missing: %s" % recording_path)
	if source.is_empty():
		return
	var view := OpenUIWorldView.new()
	view.interaction_enabled = false
	# A moved and rotated view with anchors spread around: baked parts must keep their layout
	# relative to the view, not collapse to the origin.
	view.position = Vector3(2.0, 0.0, -1.0)
	view.rotation_degrees = Vector3(0, 30, 0)
	root.add_child(view)
	var anchor_names := ["table", "card_row", "dice_tray", "enemy_floor", "board", "loot_spot", "purse", "storyteller", "counter", "shelf"]
	for i in anchor_names.size():
		var marker := Marker3D.new()
		marker.position = Vector3(-1.5 + i * 0.35, 0.6 + 0.05 * i, -1.2 + (i % 4) * 0.8)
		view.add_child(marker)
		view.register_anchor(anchor_names[i], marker)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = BoxMesh.new()
	root.add_child(floor_mesh)
	floor_mesh.name = "FloorContext"
	floor_mesh.global_position = Vector3(5.0, 0.0, 5.0)
	view.set_program(source)
	await process_frame
	await process_frame
	await create_timer(1.6).timeout  # let appear() tweens settle so scales are final
	_check(view.rendered_node_count() > 0, "view rendered no parts for %s" % recording_path)
	var scene_path := "res://baked/world_bake_smoke_%s.tscn" % str(bake_case.get("name", "case")).to_snake_case()
	var result := WORLD_BAKER.save_view_to_path(view, scene_path, [floor_mesh])
	_check(result.status == "ok", "bake failed for %s: %s" % [recording_path, JSON.stringify(result)])
	if result.status != "ok":
		view.queue_free()
		return
	var packed := load(scene_path) as PackedScene
	_check(packed != null, "baked scene missing for %s" % scene_path)
	if packed == null:
		view.queue_free()
		return
	var baked_root := packed.instantiate() as Node3D
	_check(baked_root != null, "baked root not Node3D for %s" % scene_path)
	if baked_root == null:
		view.queue_free()
		return
	root.add_child(baked_root)
	await process_frame
	var source_parts := _collect_parts(view.get_node("OpenUIWorldContent"))
	var baked_parts := _collect_parts(baked_root)
	_check(source_parts.size() == baked_parts.size(), "part count mismatch for %s (%d vs %d)" % [scene_path, source_parts.size(), baked_parts.size()])
	var distinct := {}
	for statement_id in source_parts.keys():
		var source_node := source_parts[statement_id] as Node3D
		var baked_node := baked_parts.get(statement_id) as Node3D
		_check(baked_node != null, "missing baked part %s in %s" % [statement_id, scene_path])
		if baked_node == null:
			continue
		_check(str(source_node.get_meta("openui_type", "")) == str(baked_node.get_meta("openui_type", "")),
			"type mismatch for %s in %s" % [statement_id, scene_path])
		_check(_same_props(source_node.get_meta("openui_props", {}), baked_node.get_meta("openui_props", {})),
			"props mismatch for %s in %s" % [statement_id, scene_path])
		# Baked scene root sits at the origin, so its global transforms equal view-relative ones.
		var expected: Transform3D = view.global_transform.affine_inverse() * source_node.global_transform
		_check(expected.origin.distance_to(baked_node.global_position) <= EPSILON,
			"position mismatch for %s in %s (%s vs %s)" % [statement_id, scene_path, expected.origin, baked_node.global_position])
		_check(expected.basis.get_scale().distance_to(baked_node.global_transform.basis.get_scale()) <= EPSILON,
			"scale mismatch for %s in %s" % [statement_id, scene_path])
		if not distinct.has(snappedf(baked_node.global_position.x, 0.01) * 1000.0 + baked_node.global_position.z):
			distinct[snappedf(baked_node.global_position.x, 0.01) * 1000.0 + baked_node.global_position.z] = true
	if bake_case.name == "adventure_ambush":
		_check(distinct.size() >= 3, "baked parts collapsed to %d distinct spots" % distinct.size())
	_check(baked_root.has_node("Scenery/FloorContext"), "scenery context missing in %s" % scene_path)
	var floor_baked := baked_root.get_node("Scenery/FloorContext") as Node3D
	_check(floor_baked != null and floor_baked.global_position.distance_to(view.global_transform.affine_inverse() * Vector3(5, 0, 5)) <= EPSILON, "scenery position wrong in %s" % scene_path)
	_check(baked_root.find_children("*", "OpenUIWorldView", true, false).is_empty(), "baked scene still includes world view runtime node")
	_check_readable_names(baked_root, scene_path)
	_check(baked_root.find_child("PaperStage", true, false) == null and baked_root.find_child("ScifiStage", true, false) == null, "baked dungeon scene kept an empty other-theme stage")
	baked_root.queue_free()
	floor_mesh.free()
	view.queue_free()


func _collect_parts(root_node: Node) -> Dictionary:
	var parts := {}
	if root_node == null:
		return parts
	for candidate in root_node.find_children("*", "Node3D", true, false):
		var statement_id := str((candidate as Node).get_meta("openui_statement_id", ""))
		if statement_id.is_empty():
			continue
		if not parts.has(statement_id):
			parts[statement_id] = candidate
	var root_id := str(root_node.get_meta("openui_statement_id", ""))
	if not root_id.is_empty():
		parts[root_id] = root_node
	return parts


func _same_props(left: Variant, right: Variant) -> bool:
	return JSON.stringify(left) == JSON.stringify(right)


## Names the editor shows must be readable: no generated "_MeshInstance3D_33" / "@..." leftovers.
func _check_readable_names(baked: Node, label: String) -> void:
	var bad := []
	for candidate in baked.find_children("*", "", true, true):
		if candidate.owner != baked: continue  # inner nodes of imported models are not ours to rename
		var node_name := str(candidate.name)
		if node_name.begins_with("_") or node_name.begins_with("@"): bad.append(str(baked.get_path_to(candidate)))
	_check(bad.is_empty(), "%s has generated node names: %s" % [label, str(bad.slice(0, 4))])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failure += message + "; "
