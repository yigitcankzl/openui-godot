extends SceneTree

## The Playground's Ask box. Recorded mode (the default with no proxy and no key): the three recorded
## answers are offered with their model and date and the "live answers are off" note; each streams
## through the client and push() into the right view (two panels, one 3D table), shows nodes before
## the stream ends, finishes with no errors and with the same statements, node count and tree as a
## one-shot render of the same text. Live mode with a stub endpoint: the question goes to
## <proxy>/<mode>/chat/completions as a single user message (the proxy adds the prompt), the answer
## streams in; a 429 switches the box to "limit reached", shows when the quota resets and offers the
## recorded answers. The proxy's bundled prompts match the addon's (tools/live-proxy/prompts).

const Ask := preload("res://examples/playground/playground_ask.gd")


## Records what the client sent, then replays a recording as the proxy's SSE would arrive.
class StubProxy extends OpenUIReplayTransport:
	var url := ""
	var body := {}

	func start(target: String, headers: PackedStringArray, payload: PackedByteArray) -> void:
		url = target
		body = JSON.parse_string(payload.get_string_from_utf8())
		super.start(target, headers, payload)


## Answers every request with HTTP 429, like the proxy once a limit is used up.
class LimitedProxy extends OpenUILLMTransport:
	var _active := false

	func start(_url: String, _headers: PackedStringArray, _body: PackedByteArray) -> void:
		_active = true

	func poll() -> void:
		if not _active: return
		_active = false
		response.emit(429, PackedStringArray())

	func is_active() -> bool:
		return _active


var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	_static_checks()
	var pg := (load("res://examples/playground/playground.tscn") as PackedScene).instantiate()
	root.add_child(pg)
	await process_frame
	await process_frame
	var ask: Node = pg.get("ask_box")
	ask.call("configure", "")
	_check(ask.get("recorded_row").visible and not ask.get("live_row").visible, "recorded mode shows the question box")
	_check(ask.get("note_label").visible and ask.get("note_label").text == Ask.OFF_NOTE, "no 'live answers are off' note")
	_check(ask.get("status_label").text == "Recorded · qwen3-next-80b-instruct · 2026-12-14 · pick one", "recorded label: " + ask.get("status_label").text)
	for index in Ask.RECORDINGS.size():
		var button: Button = ask.get("recorded_row").get_node("Recorded%d" % (index + 1))
		var entry := Ask.recording(index)
		_check(button.tooltip_text.contains(str(entry.model)) and button.tooltip_text.contains(str(entry.date)), "recording %d is not labelled with its model and date: %s" % [index + 1, button.tooltip_text])
		await _play(pg, ask, index)
	await _live(pg, ask)
	await _limited(pg, ask)
	for failure in _failures: print("FAIL " + failure)
	print("ask box smoke: %s" % ("OK" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)


func _static_checks() -> void:
	for mode in ["panel", "world"]:
		_check(FileAccess.get_file_as_string("res://tools/live-proxy/prompts/%s.txt" % mode) == Ask.system_prompt(mode),
			"tools/live-proxy/prompts/%s.txt is stale: run tools/live-proxy/export_prompts.gd" % mode)
	_check(Ask.system_prompt("panel").begins_with(FileAccess.get_file_as_string(Ask.PANEL_PROMPT)), "panel prompt is not the Intelligent UI prompt")
	_check(Ask.system_prompt("world").contains(Ask.WORLD_PERSONA) and Ask.system_prompt("world").ends_with(OpenUISession.RELIABILITY_TAIL), "world prompt misses its persona or tail")
	_check(Ask.guess_mode("A settings panel with volume sliders") == "panel", "guess: settings panel")
	_check(Ask.guess_mode("Two goblins ambush us at a bridge") == "world", "guess: goblins at a bridge")
	_check(Ask.quota_text({"ip": {"limit": 8, "remaining": 7}, "day": {"limit": 300, "remaining": 291}}) == "7 of 8 left this hour · 291 of 300 today", "quota text")
	_check(Ask.quota_text({"ip": {"limit": 8, "remaining": 0, "reset_in_s": 2220}, "day": {"limit": 300, "remaining": 200}}) == "8/hour used · next in 37 min", "ip limit text: " + Ask.quota_text({"ip": {"limit": 8, "remaining": 0, "reset_in_s": 2220}, "day": {"limit": 300, "remaining": 200}}))
	for index in Ask.RECORDINGS.size():
		var entry := Ask.recording(index)
		_check(not entry.is_empty() and not str(entry.model).is_empty() and str(entry.date).length() == 10 and not str(entry.question).is_empty(), "recording %d lacks question, model or date" % (index + 1))


## Streams recording `index` through the Ask box and compares the result with a one-shot render.
func _play(pg: Node, ask: Node, index: int) -> void:
	var entry := Ask.recording(index)
	var recorded := _recording_text(str(entry.path))
	(ask.get("_replay") as OpenUIReplayTransport).timing_scale = 0.15
	ask.call("play_recording", index)
	var frames := 0
	var saw_partial := false
	while (pg.get("_asking") or pg.get("_world_loading") or (pg.get("_pending_action") as Callable).is_valid() or ask.get("status") != "done") and frames < 6000:
		await process_frame
		frames += 1
		var view: Variant = pg.call("_active_view")
		if pg.get("_asking") and view != null and view.rendered_node_count() > 0 and not saw_partial and int(pg.get("_pushed_chars")) < recorded.length(): saw_partial = true
		if ask.get("status") == "error": break
	var title := "recording %d (%s)" % [index + 1, entry.mode]
	_check(ask.get("status") == "done", "%s did not finish: %s / %s" % [title, ask.get("status"), ask.get("status_label").text])
	_check(saw_partial, title + ": no node before the stream ended")
	_check(pg.get("target") == ("world" if entry.mode == "world" else "panel"), "%s rendered into %s" % [title, pg.get("target")])
	_check(pg.get("library") == ("world" if entry.mode == "world" else "intelligent_ui"), "%s used library %s" % [title, pg.get("library")])
	var editor: CodeEdit = pg.get("editor")
	_check(editor.text == recorded, title + ": the editor does not hold the streamed answer")
	var streamed: Dictionary = pg.get("last_result")
	var view: Variant = pg.call("_active_view")
	await create_timer(1.5).timeout  # removal fades and part settles finish before the tree is read
	var streamed_nodes: int = view.rendered_node_count()
	var streamed_tree := _tree(view)
	var errors := _errors(streamed)
	_check(errors.is_empty(), "%s: errors %s" % [title, errors])
	# one-shot parse of the same text in the same view
	pg.call("_render_now")
	await create_timer(1.5).timeout
	var instant: Dictionary = pg.get("last_result")
	_check(_ids(streamed) == _ids(instant), "%s: streamed statements %s, one-shot %s" % [title, _ids(streamed), _ids(instant)])
	_check(streamed_nodes == view.rendered_node_count(), "%s: streamed %d nodes, one-shot %d" % [title, streamed_nodes, view.rendered_node_count()])
	var instant_tree := _tree(view)
	if not _check(streamed_tree == instant_tree, "%s: the streamed tree differs from the one-shot tree" % title):
		var a := Array(streamed_tree); a.sort()
		var b := Array(instant_tree); b.sort()
		print("  sizes %d / %d, same multiset: %s" % [a.size(), b.size(), a == b])
		for i in mini(streamed_tree.size(), instant_tree.size()):
			if streamed_tree[i] != instant_tree[i]: print("  at %d: %s | %s" % [i, streamed_tree[i], instant_tree[i]])
	print("%-28s %-6s %3d statements %3d nodes  %4d chunks  %4d frames  %s" % [title, entry.mode, _ids(streamed).size(), streamed_nodes, int(ask.get("_chunks")), frames, DemoMode.tag(entry)])


func _live(pg: Node, ask: Node) -> void:
	var stub := StubProxy.new()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(Ask.RECORDINGS[0].path)))
	stub.load_recording(parsed)
	stub.timing_scale = 0.15
	ask.set("live_transport", stub)
	ask.call("configure", "proxy", "")  # no base: no quota request leaves the test
	ask.set("proxy_base", "http://127.0.0.1:9/api")  # quota requests are refused at once, no network
	_check(ask.get("live_row").visible and not ask.get("recorded_row").visible and not ask.get("note_label").visible, "live mode layout")
	(ask.get("question_edit") as LineEdit).text = "  A pause menu settings panel with volume sliders  "
	ask.call("submit")
	var frames := 0
	while (pg.get("_asking") or ask.get("status") == "streaming") and frames < 6000:
		await process_frame
		frames += 1
	_check(ask.get("status") == "done", "live answer did not finish: " + str(ask.get("status_label").text))
	_check(stub.url == "http://127.0.0.1:9/api/panel/chat/completions", "live request went to " + stub.url)
	_check(stub.body.get("messages", []) == [{"role": "user", "content": "A pause menu settings panel with volume sliders"}], "live request body: %s" % [stub.body])
	_check((pg.get("editor") as CodeEdit).text == _recording_text(str(Ask.RECORDINGS[0].path)), "live answer is not in the editor")
	_check(_errors(pg.get("last_result")).is_empty(), "live answer rendered with errors")
	print("live (stub proxy)             panel  %3d statements  -> %s" % [(pg.get("last_result").get("statements", []) as Array).size(), stub.url])


func _limited(pg: Node, ask: Node) -> void:
	ask.set("live_transport", LimitedProxy.new())
	var before: String = (pg.get("editor") as CodeEdit).text
	(ask.get("question_edit") as LineEdit).text = "A settings screen with three tabs"
	ask.call("submit")
	var frames := 0
	while ask.get("status") == "streaming" and frames < 300:
		await process_frame
		frames += 1
	_check(ask.get("status") == "limit", "429 did not show the limit: %s" % ask.get("status"))
	_check(ask.get("recorded_row").visible, "429 does not offer the recorded answers")
	_check(not pg.get("_asking"), "the playground still waits for the refused answer")
	_check((pg.get("editor") as CodeEdit).text == before and (pg.call("_active_view").rendered_node_count() > 0), "a refused question cleared the last program")
	var quota_request: HTTPRequest = ask.get("_quota_request")
	frames = 0
	while quota_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED and frames < 600:
		await process_frame
		frames += 1
	var quota := {"live": true, "model": "m", "ip": {"limit": 8, "used": 8, "remaining": 0, "reset_in_s": 2220}, "day": {"limit": 300, "used": 40, "remaining": 260, "reset_in_s": 50000}}
	ask.call("_on_quota", HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(quota).to_utf8_buffer())
	var text: String = ask.get("status_label").text
	_check(text.begins_with("Live limit: "), "limit status: " + text)
	_check(text.contains("next in 37 min") and text.contains("recorded ones below"), "limit status does not say when it resets: " + text)
	# the fallback plays
	(ask.get("_replay") as OpenUIReplayTransport).timing_scale = 0.1
	ask.call("play_recording", 1)
	frames = 0
	while (pg.get("_asking") or ask.get("status") != "done") and frames < 6000:
		await process_frame
		frames += 1
	_check(ask.get("status") == "done" and _errors(pg.get("last_result")).is_empty(), "the recorded fallback after a 429 did not play")
	print("429 -> %s" % text)


func _recording_text(path: String) -> String:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var text := ""
	for chunk in (parsed as Dictionary).get("chunks", []): text += str(chunk.text)
	return text


func _errors(result: Dictionary) -> Array:
	var out: Array = []
	for problem in result.get("errorObjects", result.get("errors", [])):
		if problem is Dictionary and str(problem.get("severity", "")) == "warning": continue
		out.append(str(problem.get("code", problem)) if problem is Dictionary else str(problem))
	return out


func _ids(result: Dictionary) -> Array:
	var ids: Array = []
	for statement in result.get("statements", []): ids.append(str(statement.get("id", statement)) if statement is Dictionary else str(statement))
	return ids


## Class and text of every rendered node, depth first (placeholders are gone after end_stream).
func _tree(node: Node, depth := 0) -> PackedStringArray:
	var out := PackedStringArray()
	for child in node.get_children():
		if child.is_queued_for_deletion(): continue
		var line := "%d %s" % [depth, child.get_class()]
		if child is Label or child is Button or child is RichTextLabel: line += " " + str(child.get("text"))
		out.append(line)
		out.append_array(_tree(child, depth + 1))
	return out


func _check(condition: bool, message: String) -> bool:
	if not condition: _failures.append(message)
	return condition
