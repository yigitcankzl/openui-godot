extends SceneTree

const SCENE_BAKER := preload("res://addons/openui/editor/openui_scene_baker.gd")
const LIVE_VIEW_SCRIPT := preload("res://addons/openui/runtime/openui_live_view.gd")
var _failure := ""


func _initialize() -> void:
	var view := OpenUIView.new()
	view.reveal_pacing = false
	root.add_child(view)
	view.set_program("""
$name = "Ada"
root = Col([title, nameField, apply], 1)
title = Text("Bake Test", "lg")
nameField = Input($name, "Name")
apply = Button("Apply", Action([@ToAssistant("Apply profile")]))
""")
	await process_frame
	await process_frame
	_check(view.rendered_node_count() >= 4, "view did not render expected nodes")
	var baked_path := "user://bake_scene_smoke.tscn"
	var baked_result := SCENE_BAKER.save_view_to_path(view, baked_path)
	_check(baked_result.status == "ok", "snapshot bake failed: %s" % str(baked_result))
	var baked_scene := load(baked_path) as PackedScene
	_check(baked_scene != null, "snapshot scene missing")
	var baked_root := baked_scene.instantiate() as Control
	_check(baked_root != null, "snapshot root is not a Control")
	if baked_root != null:
		_check(baked_root.name == "root", "snapshot root not named from statement id")
		var baked_ids := _statement_ids(baked_root)
		_check(baked_ids.size() == view.rendered_node_count(), "snapshot node count mismatch (%d vs %d)" % [baked_ids.size(), view.rendered_node_count()])
		for statement_id in ["root", "title", "nameField", "apply"]:
			var source := view.statement_node(statement_id)
			var baked := baked_root if statement_id == "root" else baked_root.find_child(statement_id, true, false)
			_check(source != null and baked is Control, "snapshot node missing: %s" % statement_id)
			if source == null or not baked is Control: continue
			_check((baked as Control).get_class() == source.get_class(), "snapshot type mismatch: %s" % statement_id)
			if _has_property(source, "text") and _has_property(baked, "text"):
				_check(str((baked as Object).get("text")) == str((source as Object).get("text")), "snapshot text mismatch: %s" % statement_id)
		var apply := baked_root.find_child("apply", true, false) as Control
		_check(apply != null and apply.has_meta("openui_baked_action"), "snapshot action metadata missing")
		var field := baked_root.find_child("nameField", true, false) as Control
		_check(field != null, "snapshot binding field missing")
		if field != null:
			var bindings: Array = field.get_meta("openui_baked_bindings", [])
			_check(bindings.has("$name"), "snapshot bindings metadata missing")
	var live_path := "user://bake_scene_live_smoke.tscn"
	var live_result := SCENE_BAKER.save_view_to_path(view, live_path, true)
	_check(live_result.status == "ok", "live bake failed: %s" % str(live_result))
	var live_scene := load(live_path) as PackedScene
	_check(live_scene != null, "live scene missing")
	var live_root := live_scene.instantiate()
	_check(live_root != null and live_root.get_script() == LIVE_VIEW_SCRIPT, "live bake did not use OpenUILiveView")
	if live_root != null:
		root.add_child(live_root)
		await process_frame
		await process_frame
		_check((live_root as OpenUIView).rendered_node_count() >= 4, "live scene did not render program text")
		live_root.queue_free()
	if baked_root != null: baked_root.free()
	view.queue_free()
	await process_frame
	print("bake scene: OK" if _failure.is_empty() else "bake scene: FAIL " + _failure)
	quit(0 if _failure.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "


func _statement_ids(root_node: Control) -> Array[String]:
	var ids: Array[String] = []
	for candidate in root_node.find_children("*", "Control", true, false):
		var statement_id := str((candidate as Node).get_meta("openui_statement_id", ""))
		if not statement_id.is_empty(): ids.append(statement_id)
	var root_id := str(root_node.get_meta("openui_statement_id", ""))
	if not root_id.is_empty(): ids.append(root_id)
	return ids


func _has_property(object: Object, name: String) -> bool:
	for entry: Dictionary in object.get_property_list():
		if str(entry.name) == name: return true
	return false
