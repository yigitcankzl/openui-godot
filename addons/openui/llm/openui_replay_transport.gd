class_name OpenUIReplayTransport
extends OpenUILLMTransport

var program := ""
var chunk_size := 24
var timed_chunks: Array = []
var timing_scale := 1.0
## Timed recordings normally replay on the wall clock. Frame-locked captures (Movie Maker,
## --fixed-fps shots) set this so chunk timing follows game time instead.
var game_clock := false

var _active := false
var _responded := false
var _reasoning_sent := false
var _offset := 0
var _last_ms := 0
var _started_ms := 0
var _chunk_index := 0
var _game_ms := 0.0
var _game_frame := -1


func load_recording(recording: Dictionary) -> void:
	timed_chunks.clear()
	var chunks: Variant = recording.get("chunks", [])
	if chunks is Array:
		for chunk in chunks:
			if chunk is Dictionary and chunk.has("t_ms") and chunk.get("text") is String: timed_chunks.append(chunk.duplicate(true))
	program = ""
	for chunk in timed_chunks:
		if chunk is Dictionary: program += str(chunk.get("text", ""))


func start(_url: String, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_active = true
	_responded = false
	_reasoning_sent = false
	_offset = 0
	_last_ms = Time.get_ticks_msec()
	_started_ms = _last_ms
	_chunk_index = 0
	_game_ms = 0.0
	_game_frame = Engine.get_process_frames()


func poll() -> void:
	if not _active: return
	if not _responded:
		_responded = true
		response.emit(200, PackedStringArray(["content-type: text/event-stream"]))
		return
	if not _reasoning_sent:
		_reasoning_sent = true
		data.emit("data: {\"choices\":[{\"delta\":{\"reasoning\":\"private reasoning\"}}]}\n\n".to_utf8_buffer())
		return
	if not timed_chunks.is_empty() and _chunk_index < timed_chunks.size():
		var elapsed := _elapsed_ms()
		while _chunk_index < timed_chunks.size():
			var chunk: Variant = timed_chunks[_chunk_index]
			if not chunk is Dictionary or elapsed < int(float(chunk.get("t_ms", 0)) * timing_scale): break
			_emit_text(str(chunk.get("text", "")))
			_chunk_index += 1
		return
	if timed_chunks.is_empty() and _offset < program.length():
		# One chunk per 60 Hz tick of wall time, so slow frame rates (software GL) replay at the same speed.
		var now := Time.get_ticks_msec()
		var ticks := clampi(roundi((now - _last_ms) / 16.7), 1, 300)
		_last_ms = now
		var text := program.substr(_offset, chunk_size * ticks)
		_offset += text.length()
		_emit_text(text)
		return
	if not timed_chunks.is_empty() and _chunk_index < timed_chunks.size(): return
	_active = false
	data.emit("data: [DONE]\n\n".to_utf8_buffer())
	completed.emit()


func cancel() -> void:
	_active = false


func is_active() -> bool:
	return _active


func _emit_text(text: String) -> void:
	if text.is_empty(): return
	var event := {"choices": [{"delta": {"reasoning": "", "content": text}}]}
	data.emit(("data: " + JSON.stringify(event) + "\n\n").to_utf8_buffer())


func _elapsed_ms() -> int:
	if not game_clock: return Time.get_ticks_msec() - _started_ms
	var frame := Engine.get_process_frames()
	if frame != _game_frame:
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null: _game_ms += tree.root.get_process_delta_time() * 1000.0 * (frame - _game_frame)
		_game_frame = frame
	return int(_game_ms)
