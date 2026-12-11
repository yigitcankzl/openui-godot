extends SceneTree


func _initialize() -> void:
	_native_component_checks()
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


func _native_component_checks() -> void:
	var registry := OpenUIComponentRegistry.from_file("res://addons/openui/library/intelligent_ui.spec.json")
	var row := registry.create_component("Row") as OpenUIFlexContainer
	registry.update_component(row, "Row", {"gap": 2, "align": "center", "justify": "between", "wrap": true})
	assert(not row.vertical and row.wrap and row.align == "center" and row.justify == "between", "Row flex props")
	var box := registry.create_component("Box") as OpenUIFlexContainer
	registry.update_component(box, "Box", {"direction": "row", "padding": 3, "background": "surface", "border": true})
	assert(not box.vertical and is_equal_approx(box.padding, 12.0) and box.stylebox != null, "Box native styling")
	var text := registry.create_component("Text") as OpenUITextComponents.StyledTextControl
	registry.update_component(text, "Text", {"text": "Done", "weight": "semibold", "italic": true, "lineThrough": true, "maxLines": 2})
	assert(text.line_through and text.max_lines_visible == 2, "Text style props")
	registry.update_component(text, "Text", {"text": "No line cap"})
	assert(text.max_lines_visible == -1, "Text without maxLines shows every line")
	var button := registry.create_component("Button") as Button; registry.update_component(button, "Button", {"label": "Save", "icon": "star", "variant": "outline"})
	assert(button.icon != null, "Button Lucide icon")
	var badge := registry.create_component("Badge") as OpenUITextComponents.BadgeControl; registry.update_component(badge, "Badge", {"text": "Ready", "icon": "check"})
	assert(badge.icon.texture != null, "Badge Lucide icon")
	var slider := registry.create_component("Slider")
	registry.update_component(slider, "Slider", {"min": 0, "max": 10, "value": 4, "unit": "%", "marks": [{"value": 0, "label": "0"}, {"value": 10, "label": "10"}]})
	assert(slider.get_node("Marks").get_child_count() == 2 and slider.get_node("Value").text == "4%", "Slider marks and unit")
	assert(OpenUIRichTextComponents.tex_to_bbcode("E = mc^2 + \\alpha").contains("[sup]2[/sup]"), "Math native TeX subset")
	row.free(); box.free(); text.free(); button.free(); badge.free(); slider.free()


func _programs() -> Array[String]:
	var result: Array[String] = []; var directory := DirAccess.open("res://examples/gallery")
	directory.list_dir_begin(); var file := directory.get_next()
	while not file.is_empty():
		if not directory.current_is_dir() and file.ends_with(".oui"): result.append("res://examples/gallery/" + file)
		file = directory.get_next()
	directory.list_dir_end(); result.sort(); return result
