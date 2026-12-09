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
# Incremental source cleaning: lines that ended with "\n" are comment-stripped once and kept in `_done`
# (no trailing newline; blank lines wait in `_blank_pending` until content follows, because the batch
# cleaner strips trailing whitespace). Only the unfinished last line is cleaned again on each push.
# Fenced input (```) falls back to cleaning the whole buffer every time.
var _fenced := false
var _raw_commit := 0
var _quote := ""
var _done := ""
var _blank_pending := 0
var _new_statements: Array[Dictionary] = []
var _new_completed: Array[String] = []
var _pending_statement: Dictionary = {}
var _pending_source := ""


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
	var before := _buffer.length()
	_buffer += chunk
	_refresh(before)
	_scan_completed()
	var pending := _cleaned.substr(_completed_end).strip_edges()
	var pending_statement: Dictionary = {}
	var incomplete := false
	if not pending.is_empty():
		var closed := OpenUILexer.auto_close(pending)
		var parsed := OpenUIParser.parse(pending)
		var pending_id := str(parsed.statements[0].id) if not parsed.statements.is_empty() else ""
		# A `$state = ...` tail may still be growing ("9" before "90", "#7380" before "#7380ff") and its first
		# value would freeze as the default, so it waits for its newline or end().
		var partial_state: bool = pending.begins_with("$")
		if not partial_state and not (closed.incomplete and _completed.has(pending_id)):
			# Same statements as parsing completed + pending text joined by newlines: pending adds at most one.
			if not parsed.statements.is_empty(): pending_statement = parsed.statements[parsed.statements.size() - 1]
			incomplete = closed.incomplete
			_pending_source = pending
	_pending_statement = pending_statement
	if _order.is_empty() and pending_statement.is_empty(): incomplete = true # an empty program is incomplete
	var committed := _new_statements
	_new_statements = []
	_result = _program.update_stream(committed, pending_statement, _pending_source, incomplete)
	_remove_end_only_errors()
	return _result


## The program text a batch parse would need to reproduce the last push() result (completed statements
## in order, then the pending tail). For tests.
func source_text() -> String:
	var lines: Array[String] = []
	for id in _order: lines.append(_completed[id])
	if not _pending_statement.is_empty(): lines.append(_pending_source)
	return "\n".join(lines)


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


## IDs completed since the previous call (each id is reported once per stream).
func take_new_completed_ids() -> Array[String]:
	var ids := _new_completed
	_new_completed = []
	return ids


func _refresh(before: int) -> void:
	if not _fenced and _buffer.find("```", maxi(0, before - 2)) >= 0:
		_fenced = true
	if _fenced:
		var next := OpenUILexer.preprocess(_buffer)
		if not next.begins_with(_cleaned.substr(0, _completed_end)):
			_completed_end = 0
			_completed.clear()
			_order.clear()
			_new_statements.clear()
			_new_completed.clear()
			_program.clear_statements()
		_cleaned = next
		return
	var tail := _buffer.substr(_raw_commit)
	var lines := tail.split("\n", true)
	var quote := _quote
	var committed_quote := _quote
	var committed_text := _done
	var blank := _blank_pending
	var offset := 0
	var last := lines.size() - 1
	var partial := ""
	for index in lines.size():
		var cleaned := _clean_line(lines[index], quote)
		quote = cleaned.quote
		var text: String = cleaned.text
		if index < last:
			committed_quote = quote
			offset += lines[index].length() + 1
			if committed_text.is_empty():
				if text.is_empty(): continue
				committed_text = text.strip_edges(true, false)
			elif text.is_empty():
				blank += 1
			else:
				committed_text += "\n".repeat(blank + 1) + text
				blank = 0
		else:
			partial = text
	_raw_commit += offset
	if offset > 0:
		_done = committed_text
		_blank_pending = blank
		_quote = committed_quote
	# The quote state after the unfinished line must not persist: that line is cleaned again next push.
	if partial.is_empty():
		_cleaned = _done
	elif _done.is_empty():
		_cleaned = partial.strip_edges(true, false)
	else:
		_cleaned = _done + "\n".repeat(_blank_pending + 1) + partial


## Mirrors one iteration of OpenUILexer._strip_comments with the string state carried across lines.
func _clean_line(line: String, quote: String) -> Dictionary:
	var cut := line.length()
	var i := 0
	while i < cut:
		var c := line[i]
		if not quote.is_empty():
			if c == "\\": i += 1
			elif c == quote: quote = ""
		elif c == "\"" or c == "'": quote = c
		elif c == "#" or (c == "/" and i + 1 < line.length() and line[i + 1] == "/"):
			cut = i
			break
		i += 1
	return {"text": line.substr(0, cut).strip_edges(false, true), "quote": quote}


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
		if not _completed.has(statement.id):
			_order.append(statement.id)
			_new_completed.append(statement.id)
		_completed[statement.id] = source
		_new_statements.append(statement)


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
	_fenced = false
	_raw_commit = 0
	_quote = ""
	_done = ""
	_blank_pending = 0
	_new_statements.clear()
	_new_completed.clear()
	_pending_statement = {}
	_pending_source = ""
	_initial_state.clear()
	_has_initial_state = false
	_program = OpenUIProgram.new(_spec, _functions, _include_provenance)
