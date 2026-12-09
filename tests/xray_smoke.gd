extends SceneTree

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "


func _run() -> void:
	var tokens := OpenUIXRay.tokenize_source('root = Col([title], 1)\n$gold = 120\nbutton = Button("Buy", @ToAssistant("buy"))')
	var kinds := {}
	for token in tokens: kinds[str(token.kind)] = int(kinds.get(str(token.kind), 0)) + 1
	_check(int(kinds.get("id", 0)) >= 2, "ids not tokenized")
	_check(int(kinds.get("component", 0)) >= 2, "components not tokenized")
	_check(int(kinds.get("string", 0)) >= 2, "strings not tokenized")
	_check(int(kinds.get("state", 0)) == 1, "state not tokenized")
	_check(int(kinds.get("action", 0)) == 1, "action not tokenized")
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	var view := OpenUIView.new()
	view.reveal_pacing = false
	host.add_child(view)
	await process_frame
	var xray := OpenUIXRay.new()
	xray.attach(view, host)
	var chunks: Array[String] = []
	var completed: Array[String] = []
	view.chunk_pushed.connect(func(text: String) -> void: chunks.append(text))
	view.statement_completed.connect(func(id: String) -> void: completed.append(id))
	view.push("root = Col([title], 1)\n")
	view.push("title = Title(\"Hello\", \"xl\")")
	view.end_stream()
	_check(chunks.size() == 2, "chunk signal count")
	_check(completed.has("root") and completed.has("title"), "statement mapping")
	_check(view.statement_node("title") != null, "statement node lookup")
	_check(xray._source == view.program_text(), "xray source sync")
	if _failure.is_empty():
		print("xray: OK (%d tokens, %d completed)" % [tokens.size(), completed.size()])
		quit()
	else:
		print("xray: FAIL " + _failure)
		quit(1)
