class_name OpenUIStreamParser
extends RefCounted

## Streaming OpenUI parser, a port of @openuidev/lang-core 1.3.0's createStreamParser: statements that ended
## at a newline (outside brackets, strings and ternaries) are parsed once and kept; the pending tail is
## auto-closed and parsed again on every push. Every push returns exactly what lang-core returns for the
## same prefix. `end()` returns the batch parse of the whole text.

var _spec: Dictionary
var _functions: Dictionary
var _program: OpenUIProgram
var _buffer := ""
var _cleaned := ""
var _completed_end := 0
var _completed: Dictionary = {} # id -> statement, in first-seen order
var _completed_count := 0
var _ended := false
var _result: Dictionary = {}
var _include_provenance := false
var _initial_state: Dictionary = {}
var _has_initial_state := false
var _new_completed: Array[String] = []
var _shown: Array = [] # the statements of the last result, for source_text()
# Incremental source cleaning (lang-core cleans the whole buffer on every push): lines that ended with "\n"
# are comment-stripped once into `_done`; only the unfinished last line is cleaned again. Fenced input
# (```) falls back to cleaning the whole buffer.
var _fenced := false
var _raw_commit := 0
var _quote := ""
var _done := ""
static var _tail_ref: RegEx


func _init(library_spec: Dictionary, functions: Dictionary = {}, include_provenance := false) -> void:
	_spec = library_spec
	_functions = functions
	_include_provenance = include_provenance
	_program = OpenUIProgram.new(_spec, _functions, _include_provenance)


func push(chunk: String) -> Dictionary:
	if _ended: _reset()
	if not _has_initial_state:
		_initial_state = _program.state.duplicate(true)
		_has_initial_state = true
	var before := _buffer.length()
	_buffer += chunk
	_refresh(before)
	var pending_start := _scan_completed()
	var pending := OpenUILexer.js_trim(_cleaned.substr(pending_start))
	var completed: Array = _completed.values()
	_shown = completed
	if pending.is_empty():
		_result = _program.empty_result(true) if _completed_count == 0 else _program.build(completed, false)
		return _result
	var closed := OpenUILexer.auto_close(pending)
	var parsed := OpenUIParser.parse_statements(closed.text)
	if parsed.is_empty():
		_result = _program.empty_result(closed.incomplete) if _completed_count == 0 else _program.build(completed, closed.incomplete)
		return _result
	var all := completed.duplicate()
	var pending_ids := {}
	for item in parsed:
		if _completed.has(item.id) and closed.incomplete: continue
		all.append(item)
		pending_ids[item.id] = true
	_shown = all
	_result = _program.build(all, closed.incomplete, _partial_ref(pending, pending_ids))
	return _result


## A `$name` at the very end of the stream may still be growing ("$s" before "$sel"): it is not declared
## as an implicit null state by the pending statements until it is complete.
func _partial_ref(pending: String, pending_ids: Dictionary) -> Dictionary:
	if _tail_ref == null: _tail_ref = RegEx.create_from_string("\\$\\w+\\z")
	var found := _tail_ref.search(_buffer)
	if found == null: return {}
	var tail := found.get_string()
	if not pending.ends_with(tail): return {}
	var earlier := RegEx.create_from_string("\\" + tail + "(?!\\w)")
	if earlier.search(pending.substr(0, pending.length() - tail.length())) != null: return {}
	return {"name": tail, "ids": pending_ids}


## Program text whose batch parse holds the statements of the last push() result (completed statements in
## order, then the pending tail). For tests.
func source_text() -> String:
	var lines: Array[String] = []
	for item in _shown: lines.append(item.raw)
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
	var ids: Array[String] = []
	ids.assign(_completed.keys())
	return ids


## IDs completed since the previous call (each id is reported once per stream).
func take_new_completed_ids() -> Array[String]:
	var ids := _new_completed
	_new_completed = []
	return ids


## lang-core's refreshCleaned: the preprocessed buffer; completed statements are dropped when the text they
## came from changed (a fence that turns earlier text into prose).
func _refresh(before: int) -> void:
	if not _fenced and _buffer.find("```", maxi(0, before - 2)) >= 0:
		_fenced = true
	var next := ""
	if _fenced:
		next = OpenUILexer.preprocess(_buffer)
	else:
		var tail := _buffer.substr(_raw_commit)
		var newline := tail.rfind("\n")
		if newline >= 0:
			var lines := tail.substr(0, newline).split("\n", true)
			var committed := PackedStringArray()
			for line in lines:
				var cleaned := OpenUILexer.strip_line_comment(line, _quote)
				committed.append(cleaned[0])
				_quote = cleaned[1]
			_done += "\n".join(committed) + "\n"
			_raw_commit += newline + 1
			tail = tail.substr(newline + 1)
		next = OpenUILexer.js_trim(_done + OpenUILexer.strip_line_comment(tail, _quote)[0])
	if not next.begins_with(_cleaned.substr(0, _completed_end)):
		_completed_end = 0
		_completed.clear()
		_completed_count = 0
	_cleaned = next


## lang-core's scanNewCompleted: statements that ended at a newline outside brackets, strings and ternaries.
## Returns where the pending text starts.
func _scan_completed() -> int:
	var depth := 0
	var ternary := 0
	var quote := ""
	var escaped := false
	var statement_start := _completed_end
	var i := _completed_end
	var length := _cleaned.length()
	while i < length:
		var c := _cleaned[i]
		if escaped:
			escaped = false
		elif c == "\\" and not quote.is_empty():
			escaped = true
		elif not quote.is_empty():
			if c == quote: quote = ""
		elif c == "\"" or c == "'": quote = c
		elif c == "(" or c == "[" or c == "{": depth += 1
		elif c == ")" or c == "]" or c == "}": depth = maxi(0, depth - 1)
		elif c == "?" and depth == 0: ternary += 1
		elif c == ":" and depth == 0 and ternary > 0: ternary -= 1
		elif c == "\n" and depth <= 0 and ternary <= 0:
			var peek := i + 1
			while peek < length and [" ", "\t", "\r", "\n"].has(_cleaned[peek]): peek += 1
			if not (peek < length and _cleaned[peek] == "?"):
				var text := OpenUILexer.js_trim(_cleaned.substr(statement_start, i - statement_start))
				if not text.is_empty(): _add_completed(text)
				statement_start = i + 1
				_completed_end = i + 1
		i += 1
	return statement_start


func _add_completed(text: String) -> void:
	for item in OpenUIParser.parse_statements(text):
		if not _completed.has(item.id): _new_completed.append(item.id)
		_completed[item.id] = item
		_completed_count += 1


func _reset() -> void:
	_buffer = ""
	_cleaned = ""
	_completed_end = 0
	_completed.clear()
	_completed_count = 0
	_result.clear()
	_ended = false
	_fenced = false
	_raw_commit = 0
	_quote = ""
	_done = ""
	_new_completed.clear()
	_shown = []
	_initial_state.clear()
	_has_initial_state = false
	_program = OpenUIProgram.new(_spec, _functions, _include_provenance)
