extends SceneTree


func _init() -> void:
	var view := OpenUIView.new()
	root.add_child(view)
	await process_frame
	var directory := DirAccess.open("res://tools/parity/programs")
	if directory == null:
		push_error("parity programs directory is missing")
		quit(1)
		return
	var paths: Array[String] = []
	for name in directory.get_files():
		if name.ends_with(".oui"): paths.append("res://tools/parity/programs/" + name)
	paths.sort()
	var failures: Array[String] = []
	for path in paths:
		var result := view.set_program(FileAccess.get_file_as_string(path))
		if view.rendered_node_count() == 0 or not result.get("errors", []).is_empty():
			failures.append(path)
	if paths.size() != 6 or not failures.is_empty():
		push_error("Parity programs: %d found, failures: %s" % [paths.size(), failures])
		quit(1)
		return
	print("Parity programs: %d/6 renderable" % paths.size())
	quit()
