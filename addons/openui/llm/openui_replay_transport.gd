class_name OpenUIReplayTransport
extends OpenUILLMTransport

var program := ""
var chunk_size := 24

var _active := false
var _responded := false
var _reasoning_sent := false
var _offset := 0


func start(_url: String, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_active = true
	_responded = false
	_reasoning_sent = false
	_offset = 0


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
	if _offset < program.length():
		var text := program.substr(_offset, chunk_size)
		_offset += text.length()
		var event := {"choices": [{"delta": {"reasoning": "", "content": text}}]}
		data.emit(("data: " + JSON.stringify(event) + "\n\n").to_utf8_buffer())
		return
	_active = false
	data.emit("data: [DONE]\n\n".to_utf8_buffer())
	completed.emit()


func cancel() -> void:
	_active = false


func is_active() -> bool:
	return _active
