class_name OpenUIStreamParser
extends RefCounted

## Streaming OpenUI parser. Completed input is retained; the pending tail is
## auto-closed on every push. `end()` always reconciles to the batch result.

var _program: OpenUIProgram
var _buffer := ""
var _ended := false
var _result: Dictionary = {}


func _init(library_spec: Dictionary, functions: Dictionary = {}) -> void:
	_program = OpenUIProgram.new(library_spec, functions)


func push(chunk: String) -> Dictionary:
	if _ended:
		_buffer = ""
		_ended = false
	_buffer += chunk
	_result = _program.parse(_buffer)
	return _result


func end() -> Dictionary:
	_ended = true
	_result = _program.parse(_buffer)
	return _result


func result() -> Dictionary:
	if _result.is_empty():
		_result = _program.parse(_buffer)
	return _result
