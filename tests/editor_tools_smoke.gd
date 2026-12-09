extends SceneTree

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "


func _run() -> void:
	var root := (load("res://examples/editor_demo/editor_demo.tscn") as PackedScene).instantiate()
	self.root.add_child(root)
	var goblin := root.get_node("Goblin")
	var orc := root.get_node("Orc")
	var selection := OpenUIEditorTools.get_selection(root, [goblin, orc, self.root])
	_check(selection.size() == 2, "selection size %d" % selection.size())
	_check(selection[0].path == "Goblin" and selection[0].properties.speed == 4.0 and selection[0].properties.hp == 30, "goblin props")
	_check(selection[0].properties.tint == "#59b34d", "tint %s" % selection[0].properties.get("tint"))
	_check(selection[0].ranges.hp.max == 200.0, "range hint")
	_check(selection[0].properties.has("position") and selection[0].properties.has("modulate"), "core props")
	var tree := OpenUIEditorTools.get_scene_tree(root)
	_check(tree.size() == 4 and tree[1].script == "enemy.gd", "tree")
	var tiny := OpenUIEditorTools.get_scene_tree(root, 6, 2)
	_check(tiny.size() == 2, "tree cap")
	var result := OpenUIEditorTools.set_property(root, "Goblin", "speed", "7.5")
	_check(result.status == "ok" and goblin.speed == 7.5, "set speed %s" % str(result))
	result = OpenUIEditorTools.set_properties(root, [
		{"node_path": "Goblin", "property": "hp", "value": 61.4},
		{"node_path": "Orc", "property": "tint", "value": "#ff0000"},
		{"node_path": "Orc", "property": "aggressive", "value": false},
		{"node_path": "Wraith", "property": "position", "value": [10, 20]},
	])
	_check(result.status == "ok" and goblin.hp == 61 and orc.tint == Color("#ff0000") and not orc.aggressive, "batch")
	_check(root.get_node("Wraith").position == Vector2(10, 20), "vector")
	var before: int = goblin.hp
	result = OpenUIEditorTools.set_properties(root, [
		{"node_path": "Goblin", "property": "hp", "value": 5},
		{"node_path": "Nope", "property": "hp", "value": 5},
	])
	_check(result.status == "node_not_found" and goblin.hp == before, "atomic reject")
	_check(OpenUIEditorTools.set_property(root, "Goblin", "bogus", 1).status == "unknown_property", "unknown property")
	_check(OpenUIEditorTools.set_property(root, "Goblin", "hp", 1).status == "ok", "hp set")
	# undo path: a minimal recorder stands in for EditorUndoRedoManager
	var recorder := UndoRecorder.new()
	result = OpenUIEditorTools.set_properties(root, [{"node_path": "Orc", "property": "hp", "value": 150}], recorder)
	_check(result.status == "ok" and recorder.actions == 1 and recorder.dos == 1 and recorder.undos == 1 and recorder.committed, "undo manager calls")
	var picked := [null]
	result = OpenUIEditorTools.select(root, "Wraith", func(node: Node) -> void: picked[0] = node)
	_check(result.status == "ok" and picked[0] == root.get_node("Wraith"), "select")
	_check(OpenUIEditorTools.select(root, "Zzz", Callable()).status == "node_not_found", "select missing")
	var registry := OpenUIEditorTools.make_registry()
	_check(registry.has_renderer("ColorField"), "ColorField renderer")
	var program := OpenUILibrary.new(registry.spec)
	_check(program.components.has("ColorField") and program.components.ColorField.bindable.has("color"), "ColorField bindable")
	var view := OpenUIView.new()
	view.library = registry
	view.reveal_pacing = false
	self.root.add_child(view)
	view.set_program("$c = \"#112233\"\nroot = Col([ColorField($c, \"Tint\")])")
	await process_frame
	await process_frame
	_check(view.rendered_node_count() >= 2, "colorfield renders")
	print("editor tools: OK" if _failure.is_empty() else "editor tools: FAIL " + _failure)
	quit(0 if _failure.is_empty() else 1)


class UndoRecorder:
	extends RefCounted
	var actions := 0
	var dos := 0
	var undos := 0
	var committed := false

	func create_action(_name: String, _mode: int = 0, _context: Object = null) -> void: actions += 1
	func add_do_property(object: Object, property: String, value: Variant) -> void:
		dos += 1
		object.set(property, value)
	func add_undo_property(_object: Object, _property: String, _value: Variant) -> void: undos += 1
	func commit_action() -> void: committed = true
