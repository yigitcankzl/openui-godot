extends SceneTree

var _chunks: Array[String] = []
var _done := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var client := OpenUILLMClient.new()
	var replay := OpenUIReplayTransport.new()
	replay.load_recording({"model": "smoke", "date": "2026-12-09", "prompt": "test", "chunks": [
		{"t_ms": 0, "text": "root = Area([focus])\n"},
		{"t_ms": 35, "text": "focus = CameraFocus(\"table\")"},
	]})
	client.configuration = {"api_base": "http://replay", "api_key": "replay", "model": "smoke"}
	client.set_transport(replay)
	root.add_child(client)
	client.chunk.connect(func(text: String) -> void: _chunks.append(text))
	client.done.connect(func(_text: String) -> void: _done = true)
	var started := Time.get_ticks_msec()
	assert(client.start([]))
	while not _done and Time.get_ticks_msec() - started < 1000: await process_frame
	assert(_done)
	assert(_chunks == ["root = Area([focus])\n", "focus = CameraFocus(\"table\")"])
	assert(Time.get_ticks_msec() - started >= 30)
	assert(replay.program == "".join(_chunks))
	print("ouirec replay smoke: OK (2 chunks kept original timing)")
	quit()
