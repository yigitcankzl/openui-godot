extends SceneTree
## End to end on desktop, driven by godot_e2e.test.mjs: the Playground's Ask box talks to a real
## server.mjs (in front of a fake upstream) through OPENUI_ASK_PROXY: quota on open, one live answer
## streamed over HTTP into the panel, the quota going down, then a 429 that shows the reset time and
## the recorded answers. Prints "ask e2e: OK" on success.

var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var pg := (load("res://examples/playground/playground.tscn") as PackedScene).instantiate()
	root.add_child(pg)
	var ask: Node = pg.get("ask_box")
	_check(ask.get("live_mode") == "proxy", "not in proxy mode: '%s'" % ask.get("live_mode"))
	await _until(func() -> bool: return not (ask.get("quota") as Dictionary).is_empty(), 600)
	print("on open: " + ask.get("status_label").text)
	_check(ask.get("status_label").text.contains("2 of 2 left this hour"), "quota on open: " + ask.get("status_label").text)
	(ask.get("question_edit") as LineEdit).text = "A pause menu settings panel"
	ask.call("submit")
	await _until(func() -> bool: return ask.get("status") != "streaming" and not pg.get("_asking"), 1800)
	_check(ask.get("status") == "done", "live answer: %s · %s" % [ask.get("status"), ask.get("status_label").text])
	_check(int(ask.get("_chunks")) > 3, "answer came in %d chunks" % int(ask.get("_chunks")))
	var result: Dictionary = pg.get("last_result")
	_check((result.get("statements", []) as Array).size() > 3 and (result.get("errorObjects", []) as Array).is_empty(), "answer rendered %s" % [result.get("errorObjects", [])])
	await _until(func() -> bool: return ask.get("status_label").text.contains("1 of 2 left"), 600)
	print("after the answer: " + ask.get("status_label").text)
	_check(ask.get("status_label").text.contains("1 of 2 left this hour"), "quota after one answer: " + ask.get("status_label").text)
	# second ask uses the last one; the third is refused
	ask.call("submit")
	await _until(func() -> bool: return ask.get("status") != "streaming" and not pg.get("_asking"), 1800)
	ask.call("submit")
	await _until(func() -> bool: return ask.get("status") == "limit" and ask.get("status_label").text.contains("next in"), 900)
	print("after the limit: " + ask.get("status_label").text)
	_check(ask.get("status") == "limit" and ask.get("recorded_row").visible, "429 did not offer the recorded answers")
	_check(ask.get("status_label").text.contains("2/hour used · next in 60 min"), "limit text: " + ask.get("status_label").text)
	for failure in _failures: print("FAIL " + failure)
	print("ask e2e: %s" % ("OK" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)


func _until(condition: Callable, frames: int) -> void:
	for i in frames:
		if condition.call(): return
		await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition: _failures.append(message)
