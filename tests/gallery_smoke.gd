extends SceneTree


func _initialize() -> void:
	var passed := 0
	var paths := _programs()
	var registry := OpenUIComponentRegistry.from_file("res://addons/openui/library/intelligent_ui.spec.json")
	for component in registry.spec.get("schema", {}).get("properties", {}): assert(registry.has_renderer(component), "missing renderer: " + component)
	for path in paths:
		var view := OpenUIView.new(); view.reveal_pacing = false; view.custom_minimum_size = Vector2(800, 500); root.add_child(view)
		var result := view.set_program(FileAccess.get_file_as_string(path))
		var root_node := view.statement_node("root")
		view.set_theme_preset("parchment")
		assert(view.statement_node("root") == root_node, "theme switch rebuilt " + path)
		if result.get("errors", []).is_empty(): passed += 1
		else: print("FAIL %s: %s" % [path, JSON.stringify(result.errors)])
		view.free()
	print("gallery: %d/%d" % [passed, paths.size()])
	quit(0 if paths.size() == 6 and passed == paths.size() else 1)


func _programs() -> Array[String]:
	var result: Array[String] = []; var directory := DirAccess.open("res://examples/gallery")
	directory.list_dir_begin(); var file := directory.get_next()
	while not file.is_empty():
		if not directory.current_is_dir() and file.ends_with(".oui"): result.append("res://examples/gallery/" + file)
		file = directory.get_next()
	directory.list_dir_end(); result.sort(); return result
