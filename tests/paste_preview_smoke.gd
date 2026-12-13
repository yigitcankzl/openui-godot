extends SceneTree

## The editor dock's "Paste OpenUI Lang" mode (OpenUIPastePreview) outside the editor: the sample
## renders, a pasted default-library program switches the library by itself and renders without
## errors, and Stream replays it chunk by chunk (with placeholders) to the same tree.

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var preview := OpenUIPastePreview.new()
	preview.size = Vector2(420, 900)
	root.add_child(preview)
	await process_frame
	_check(preview.library == "intelligent_ui", "sample library: " + preview.library)
	_check(preview.view.rendered_node_count() > 3, "sample rendered %d nodes" % preview.view.rendered_node_count())
	_check(preview.info.text.contains("no errors"), "sample status: " + preview.info.text)

	var showcase := FileAccess.get_file_as_string("res://examples/default_library/showcase.oui")
	preview.editor.text = showcase
	var once := preview.render()
	_check(preview.library == "default", "showcase library: " + preview.library)
	_check(once.get("root") != null, "showcase has no root")
	var errors := (once.get("errors", []) as Array).filter(func(e: Dictionary) -> bool: return str(e.get("severity", "error")) != "warning")
	_check(errors.is_empty(), "showcase errors: %s" % [errors])
	var expected := JSON.stringify(once.get("root"))

	preview.stream()
	var placeholders := 0
	var started := Time.get_ticks_msec()
	while preview.streaming and Time.get_ticks_msec() - started < 180000:
		placeholders = maxi(placeholders, preview.view.placeholder_count())
		await process_frame
	_check(placeholders > 0, "Stream never showed a placeholder")
	_check(preview.view.placeholder_count() == 0, "placeholders left after Stream")
	_check(JSON.stringify(preview.view.last_result.get("root")) == expected, "streamed tree differs from Render")
	print("paste preview: library %s, %d placeholders at most while streaming, status '%s'" % [preview.library, placeholders, preview.info.text])
	if failures.is_empty():
		print("paste_preview_smoke: OK")
		quit(0)
	else:
		for failure in failures: print("FAIL " + failure)
		quit(1)


func _check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
