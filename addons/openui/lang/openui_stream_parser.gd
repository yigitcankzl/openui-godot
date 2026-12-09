class_name OpenUIStreamParser
extends RefCounted

## Streaming OpenUI parser. Completed input is retained; the pending tail is
## auto-closed on every push. `end()` always reconciles to the batch result.

var _spec: Dictionary
var _functions: Dictionary
var _program: OpenUIProgram
var _buffer := ""
var _cleaned := ""
var _completed_end := 0
var _completed: Dictionary = {}
var _order: Array[String] = []
var _ended := false
var _result: Dictionary = {}
var _include_provenance := false
var _initial_state: Dictionary = {}
var _has_initial_state := false


func _init(library_spec: Dictionary, functions: Dictionary = {}, include_provenance := false) -> void:
	_spec = library_spec
	_functions = functions
	_include_provenance = include_provenance
	_program = OpenUIProgram.new(_spec, _functions, _include_provenance)


func push(chunk: String) -> Dictionary:
	if _ended:
		_reset()
	if not _has_initial_state:
		_initial_state = _program.state.duplicate(true)
		_has_initial_state = true
	_buffer += chunk
	_refresh()
	_scan_completed()
	var pending := _cleaned.substr(_completed_end).strip_edges()
	var source_lines: Array[String] = []
	for id in _order: source_lines.append(_completed[id])
	if not pending.is_empty():
		var closed := OpenUILexer.auto_close(pending)
		var parsed := OpenUIParser.parse(pending)
		var pending_id := str(parsed.statements[0].id) if not parsed.statements.is_empty() else ""
		# A `$state = ...` tail may still be growing ("9" before "90", "#7380" before "#7380ff") and its first
		# value would freeze as the default, so it waits for its newline or end().
		var partial_state: bool = pending.begins_with("$")
		if not partial_state and not (closed.incomplete and _completed.has(pending_id)):
			source_lines.append(pending)
	_result = _program.parse("\n".join(source_lines))
	_remove_end_only_errors()
	return _result


func end() -> Dictionary:
	_ended = true
	# Discard partial defaults before the full parse: streaming equals batch parsing.
	if not _has_initial_state: _initial_state = _program.state.duplicate(true)
	_program = OpenUIProgram.new(_spec, _functions, _include_provenance)
	_program.state = _initial_state
	_result = _program.parse(_buffer)
	return _result


func result() -> Dictionary:
	if _result.is_empty():
		_result = push("")
	return _result


func program() -> OpenUIProgram:
	return _program


## IDs whose statements have ended at a newline during streaming.
func completed_ids() -> Array[String]:
	return _order.duplicate()


func _refresh() -> void:
	var next := OpenUILexer.preprocess(_buffer)
	if not next.begins_with(_cleaned.substr(0, _completed_end)):
		_completed_end = 0
		_completed.clear()
		_order.clear()
	_cleaned = next


func _scan_completed() -> void:
	var depth := 0
	var ternary := 0
	var quote := ""
	var escaped := false
	var statement_start := _completed_end
	var i := _completed_end
	while i < _cleaned.length():
		var c := _cleaned[i]
		if escaped:
			escaped = false
			i += 1
			continue
		if not quote.is_empty():
			if c == "\\": escaped = true
			elif c == quote: quote = ""
			i += 1
			continue
		if c == "\"" or c == "'": quote = c
		elif c == "(" or c == "[" or c == "{": depth += 1
		elif (c == ")" or c == "]" or c == "}") and depth > 0: depth -= 1
		elif c == "?" and depth == 0: ternary += 1
		elif c == ":" and depth == 0 and ternary > 0: ternary -= 1
		elif c == "\n" and depth == 0 and ternary == 0:
			var peek := i + 1
			while peek < _cleaned.length() and [" ", "\t", "\r", "\n"].has(_cleaned[peek]): peek += 1
			if peek < _cleaned.length() and _cleaned[peek] == "?":
				i += 1
				continue
			_cache_statement(_cleaned.substr(statement_start, i - statement_start).strip_edges())
			statement_start = i + 1
			_completed_end = i + 1
		i += 1


func _cache_statement(source: String) -> void:
	if source.is_empty(): return
	var parsed := OpenUIParser.parse(source)
	for statement in parsed.statements:
		if not _completed.has(statement.id): _order.append(statement.id)
		_completed[statement.id] = source


func _remove_end_only_errors() -> void:
	var summaries: Array = _result.get("errors", [])
	var objects: Array = _result.get("errorObjects", [])
	_result.errors = summaries.filter(func(error: Dictionary) -> bool: return error.code != "no-root")
	_result.errorObjects = objects.filter(func(error: Dictionary) -> bool: return error.code != "no-root")


func _reset() -> void:
	_buffer = ""
	_cleaned = ""
	_completed_end = 0
	_completed.clear()
	_order.clear()
	_result.clear()
	_ended = false
	_initial_state.clear()
	_has_initial_state = false
	_program = OpenUIProgram.new(_spec, _functions, _include_provenance)
