extends SceneTree

## The Playground: every sample is detected as the right library, streams in small chunks through
## the real _process path to the same statements and node count as an instant render, with no
## errors (the deliberately broken sample reports exactly its typo and its missing reference);
## Y cycles every theme of the target and keeps the program text and nodes; pasted text replaces
## the program and streams; a hand edit shows "Custom program" in the sample menu; the Y hint is
## clickable; chunk splitting is lossless in every mode.

const EXPECTED_LIBRARY := ["default", "default", "default", "default", "intelligent_ui", "game", "world", "world", "default", "default", "world"]

var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var pg := (load("res://examples/playground/playground.tscn") as PackedScene).instantiate()
	root.add_child(pg)
	await process_frame
	await process_frame
	var samples: Array = pg.get("SAMPLES")
	_check(samples.size() == EXPECTED_LIBRARY.size(), "sample count %d" % samples.size())
	_check(int(pg.get("last_result").get("statements", []).size()) > 0, "the first sample renders on open")
	for index in samples.size():
		await _sample(pg, index)
	_split_checks(pg)
	await _paste(pg)
	for failure in _failures: print("FAIL " + failure)
	print("playground smoke: %s" % ("OK" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)


func _sample(pg: Node, index: int) -> void:
	var title := str(pg.get("SAMPLES")[index].title)
	pg.call("_load_sample", index, false)
	var text: String = pg.get("editor").text
	_check(not text.strip_edges().is_empty(), title + ": empty sample")
	var detected: String = pg.call("detect_library", text)
	_check(detected == EXPECTED_LIBRARY[index], "%s: detected %s, expected %s" % [title, detected, EXPECTED_LIBRARY[index]])
	# instant render first (it also loads the 3D table for world programs)
	pg.call("_render_now")
	var waited := 0
	while pg.get("_world_loading") or (pg.get("_pending_action") as Callable).is_valid():
		await process_frame
		waited += 1
		if waited > 600: break
	await process_frame
	var instant: Dictionary = pg.get("last_result")
	var view: Variant = pg.call("_active_view")
	var instant_nodes: int = view.rendered_node_count()
	_check(instant_nodes > 0, title + ": instant render made no nodes")
	# stream in small chunks through the playground's own frame loop
	var slider: HSlider = pg.get("chunk_slider")
	slider.value = 2 if EXPECTED_LIBRARY[index] == "world" else 1   # 4 or 2 characters per push
	(pg.get("rate_slider") as HSlider).value = (pg.get("RATES") as Array).size() - 1
	pg.call("_start_stream")
	_check(pg.get("_streaming"), title + ": stream did not start")
	var frames := 0
	var saw_partial := false
	while pg.get("_streaming") and frames < 20000:
		await process_frame
		frames += 1
		if not saw_partial and view.rendered_node_count() > 0 and int(pg.get("_chunk_index")) < (pg.get("_chunks") as PackedStringArray).size(): saw_partial = true
	_check(not pg.get("_streaming"), title + ": stream never finished")
	_check(saw_partial, title + ": no node appeared before the stream ended")
	var streamed: Dictionary = pg.get("last_result")
	_check((streamed.get("statements", []) as Array).size() == (instant.get("statements", []) as Array).size(), "%s: streamed %d statements, instant %d" % [title, (streamed.get("statements", []) as Array).size(), (instant.get("statements", []) as Array).size()])
	_check(view.rendered_node_count() == instant_nodes, "%s: streamed %d nodes, instant %d" % [title, view.rendered_node_count(), instant_nodes])
	var errors: Array = []
	for problem in streamed.get("errorObjects", []):
		if str((problem as Dictionary).get("severity", "")) != "warning": errors.append("%s:%s" % [problem.get("code"), problem.get("component", "")])
	if title.begins_with("Broken"):
		_check(errors == ["unknown-component:Calout"], "%s: errors %s" % [title, errors])
		_check(streamed.get("unresolved", []) == ["missingButton"], "%s: unresolved %s" % [title, streamed.get("unresolved")])
		var list: ItemList = pg.get("errors_list")
		_check(list.visible and list.item_count == 2 and list.get_item_text(0).contains("line 4"), "%s: error list %s" % [title, list.get_item_text(0) if list.item_count > 0 else "empty"])
	else:
		_check(errors.is_empty(), "%s: errors %s" % [title, errors])
	# Y: every theme of the target, program text and node count unchanged
	var themes: Array = pg.get("WORLD_THEMES") if pg.get("target") == "world" else pg.get("PANEL_THEMES")
	var seen: Array[String] = []
	for step in themes.size():
		var key := InputEventKey.new()
		key.keycode = KEY_Y
		key.pressed = true
		pg.call("_unhandled_key_input", key)
		await process_frame
		seen.append(pg.call("current_theme_id"))
		_check(view.program_text() == text, "%s: theme %s changed the program text" % [title, seen[-1]])
		_check(view.rendered_node_count() == instant_nodes, "%s: theme %s changed the node count to %d" % [title, seen[-1], view.rendered_node_count()])
		_check((pg.get("theme_pick") as OptionButton).get_item_text((pg.get("theme_pick") as OptionButton).selected) == str(themes[posmod(themes.find_custom(func(e: Dictionary) -> bool: return e.id == seen[-1]), themes.size())].name), "%s: theme picker out of sync" % title)
	_check(seen.size() == themes.size() and seen[-1] == str(themes[0].id), "%s: Y did not cycle every theme: %s" % [title, seen])
	if pg.get("target") == "world": await create_timer(1.2).timeout  # let the last flip settle
	print("%-48s %-14s %3d statements %3d nodes  stream %4d frames  themes %s" % [title, detected, (streamed.get("statements", []) as Array).size(), instant_nodes, frames, ",".join(seen)])


func _split_checks(pg: Node) -> void:
	for index in (pg.get("SAMPLES") as Array).size():
		var text: String = pg.call("sample_text", index)
		for size in pg.get("CHUNKS"):
			var chunks: PackedStringArray = pg.call("split_chunks", text, size)
			_check("".join(chunks) == text, "split %d loses text in sample %d" % [size, index])
	var statements: PackedStringArray = pg.call("split_chunks", 'a = Stack([\n  b\n])\nb = TextContent("x")\n$s = 1', -2)
	_check(statements.size() == 3 and statements[0] == "a = Stack([\n  b\n])\n", "statement split keeps continuation lines: %s" % [statements])


func _paste(pg: Node) -> void:
	pg.call("_on_clipboard_text", 'root = Stack([t])\nt = TextContent("Pasted from the clipboard")', "replace")
	var editor: CodeEdit = pg.get("editor")
	_check(editor.text.contains("Pasted from the clipboard"), "paste did not replace the program")
	_check(pg.get("_streaming") and pg.get("library") == "default", "paste did not start a default-library stream")
	while pg.get("_streaming"): await process_frame
	_check((pg.get("last_result").get("statements", []) as Array).size() == 2, "pasted program did not render")
	editor.set_caret_line(1)
	editor.set_caret_column(editor.get_line(1).length())
	pg.call("_on_clipboard_text", "\nu = TextContent(\"inserted\")", "insert")
	_check(editor.get_line_count() == 3 and editor.get_line(2).begins_with("u = "), "Ctrl+V text did not go in at the caret: %s" % editor.text)
	await process_frame  # TextEdit emits text_changed deferred
	var samples: OptionButton = pg.get("samples")
	_check(samples.selected == -1 and samples.text == "Custom program", "an edited program still shows '%s' in the sample menu" % samples.text)
	pg.call("_load_sample", 0, false)
	await process_frame
	_check(samples.selected == 0, "loading a sample marked it as a hand edit: '%s'" % samples.text)
	# the "Y next" hint is also a button, for when the editor has the keyboard and Y types
	editor.grab_focus()
	await process_frame
	var next: Control = pg.find_child("NextTheme", true, false)
	var before: String = pg.call("current_theme_id")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	next.gui_input.emit(click)
	_check(pg.call("current_theme_id") != before, "clicking the Y hint did not switch the theme")


func _check(condition: bool, message: String) -> bool:
	if not condition: _failures.append(message)
	return condition
