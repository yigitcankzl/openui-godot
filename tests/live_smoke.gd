extends SceneTree

var _complete := false
var _failure := ""
var _pushes := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var harness := Node.new()
	root.add_child(harness)
	var view := OpenUIView.new()
	view.reveal_pacing = false
	view.name = "View"
	view.custom_minimum_size = Vector2(900, 600)
	harness.add_child(view)
	var client := OpenUILLMClient.new()
	client.name = "Client"
	harness.add_child(client)
	var real := OpenUILLMClient.is_configured() and not OS.get_cmdline_user_args().has("replay")
	if not real:
		var replay := OpenUIReplayTransport.new()
		replay.program = FileAccess.get_file_as_string("res://examples/live_2d/recordings/blacksmith.oui")
		client.configuration = {"api_base": "http://replay", "api_key": "replay", "model": "recorded"}
		client.set_transport(replay)
	var session := OpenUISession.new()
	session.name = "Session"
	session.view_path = NodePath("../View")
	session.client_path = NodePath("../Client")
	harness.add_child(session)
	client.chunk.connect(func(_text: String) -> void: _pushes += 1)
	session.response_done.connect(func(_program: String) -> void: _complete = true)
	session.failed.connect(func(message: String) -> void: _failure = message; _complete = true)
	session.ask("Create a compact offline blacksmith shop using positional arguments only: root = Col([title, gold, items], 2); title = Title(\"Blacksmith Shop\", \"xl\"); gold = Text(\"Gold: 500\", \"lg\"); items = Grid([item1, item2, item3], 3, 240, 12); each item is Card([Title(name, \"md\"), Text(price, \"lg\"), Button(\"Buy\", @ToAssistant(message))], \"soft\", 2, 8). Use literal strings for each name, price, and message. Do not use Image, Query, named prop objects, or URLs. Return only strict openui-lang.")
	var deadline := Time.get_ticks_msec() + 120000
	while not _complete and Time.get_ticks_msec() < deadline: await process_frame
	var problem := ""
	if not _complete: problem = "live request timed out"
	elif not _failure.is_empty(): problem = _failure
	elif _pushes <= 5: problem = "expected more than 5 streamed chunks, got %d" % _pushes
	elif not view.last_result.get("errors", []).is_empty(): problem = JSON.stringify(view.last_result.get("errors", []))
	elif view.rendered_node_count() <= 0: problem = "live program rendered no nodes"
	elif session.current_program.contains("private reasoning"): problem = "reasoning delta reached the program"
	if not problem.is_empty():
		quit(1)
		assert(false, problem)
		return
	assert(_pushes > 5)
	print("live: OK (" + ("real" if real else "replay") + ")")
	quit()
