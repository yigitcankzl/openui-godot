class_name OpenUILexer
extends RefCounted

## Source preparation and tokenization for OpenUI Lang 1.0, a port of @openuidev/lang-core 1.3.0
## (src/parser/lexer.ts, statements.ts and the preprocessing in parser.ts): fences, comments, auto-closing,
## tokens and statement splitting behave exactly as the official parser's.

const VALUE_TOKENS: Array[String] = [
	"num", "str", "ident", "type", "rparen", "rbrack", "true", "false", "null", "state", "at"
]
const _SINGLE := {"(": "lparen", ")": "rparen", "[": "lbrack", "]": "rbrack", "{": "lbrace", "}": "rbrace", ",": "comma", ":": "colon", ".": "dot", "?": "question", "+": "plus", "*": "star", "%": "percent"}
const _PAIRED := {"=": ["equals", "eq"], "!": ["not", "neq"], ">": ["gt", "gte"], "<": ["lt", "lte"]}
## Characters JavaScript's String.prototype.trim() removes.
const _JS_SPACE := " \t\n\r\u000b\u000c                 　﻿"

static var _statement_start: RegEx
static var _fence_line: RegEx
static var _leading_comments: RegEx


## Clean model output for parsing: strip markdown fences, line comments and surrounding whitespace.
static func preprocess(source: String) -> String:
	return js_trim(strip_comments(strip_fences(js_trim(source))))


## Whitespace trimming with JavaScript's definition of whitespace.
static func js_trim(text: String, start := true, end := true) -> String:
	var from := 0
	var to := text.length()
	if start:
		while from < to and _JS_SPACE.contains(text[from]): from += 1
	if end:
		while to > from and _JS_SPACE.contains(text[to - 1]): to -= 1
	return text if from == 0 and to == text.length() else text.substr(from, to - from)


## True when the text starts an OpenUI Lang statement (`name =` or `$name =`).
static func starts_statement(line: String) -> bool:
	if _statement_start == null: _statement_start = RegEx.create_from_string("^\\s*\\$?[A-Za-z_]\\w*\\s*=(?!=)")
	return _statement_start.search(line) != null


## Extract the program from markdown code fences, or return the input when no fence holds one.
static func strip_fences(source: String) -> String:
	if not source.contains("```"):
		return source
	if _fence_line == null: _fence_line = RegEx.create_from_string("^[ \\t]*```[ \\t]*([\\w.+-]*)[ \\t]*(.*?)[ \\t]*\\r?$")
	var blocks: Array[String] = []
	var outside: Array[String] = []
	var body: Array[String] = []
	var in_body := false
	var script := false
	var scan := [false, 0] # an open "..." string, the bracket depth
	for line in source.split("\n", true):
		var fence: RegExMatch = null if scan[0] else _fence_line.search(line)
		if fence == null:
			if script: continue
			if in_body: body.append(line)
			else: outside.append(line)
			if scan[0] or scan[1] > 0 or in_body or starts_statement(line): _scan_code(line, scan)
			continue
		scan[1] = 0
		var tag := fence.get_string(1)
		var rest := fence.get_string(2)
		if in_body:
			if not script: blocks.append("\n".join(body))
			in_body = false
			script = false
			continue
		if rest.contains("```"): continue
		script = tag.to_lower() == "openui-js"
		body = []
		in_body = true
		if starts_statement(rest): body.append(rest)
		elif not tag.is_empty() and rest.begins_with("=") and not rest.begins_with("=="): body.append(tag + " " + rest)
	if in_body and not script: blocks.append("\n".join(body))
	for block in blocks:
		if _block_starts_program(block): return "\n".join(blocks)
	var outside_program := false
	for line in outside:
		if starts_statement(line): outside_program = true
	var all_empty := true
	for block in blocks:
		if not js_trim(block).is_empty(): all_empty = false
	return "\n".join(outside) if outside_program or all_empty else "\n".join(blocks)


## Remove `//` and `#` line comments outside strings; a line with a comment loses its trailing whitespace.
static func strip_comments(source: String) -> String:
	var lines := source.split("\n", true)
	var quote := ""
	for index in lines.size():
		var cleaned := strip_line_comment(lines[index], quote)
		lines[index] = cleaned[0]
		quote = cleaned[1]
	return "\n".join(lines)


## One line of strip_comments(): returns [line without its comment, string quote open after the line].
static func strip_line_comment(line: String, quote: String) -> Array:
	var i := 0
	var length := line.length()
	while i < length:
		var c := line[i]
		if not quote.is_empty():
			if c == "\\" and i + 1 < length: i += 1
			elif c == quote: quote = ""
		elif c == "\"" or c == "'": quote = c
		elif c == "#" or (c == "/" and i + 1 < length and line[i + 1] == "/"):
			return [js_trim(line.substr(0, i), false, true), quote]
		i += 1
	return [line, quote]


## Close unclosed strings and brackets so partial input parses. {text, incomplete}.
static func auto_close(source: String) -> Dictionary:
	var stack: Array[String] = []
	var quote := ""
	var escaped := false
	for i in source.length():
		var c := source[i]
		if escaped:
			escaped = false
			continue
		if c == "\\" and not quote.is_empty():
			escaped = true
			continue
		if not quote.is_empty():
			if c == quote: quote = ""
			continue
		if c == "\"" or c == "'":
			quote = c
		elif c == "(" or c == "[" or c == "{":
			stack.append(c)
		elif c == ")" and not stack.is_empty() and stack.back() == "(":
			stack.pop_back()
		elif c == "]" and not stack.is_empty() and stack.back() == "[":
			stack.pop_back()
		elif c == "}" and not stack.is_empty() and stack.back() == "{":
			stack.pop_back()
	var incomplete := not quote.is_empty() or not stack.is_empty()
	if not incomplete: return {"text": source, "incomplete": false}
	var result := source
	if not quote.is_empty():
		if escaped: result += "\\"
		result += quote
	for i in range(stack.size() - 1, -1, -1):
		result += {"(": ")", "[": "]", "{": "}"}[stack[i]]
	return {"text": result, "incomplete": true}


static func tokenize(source: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var i := 0
	var n := source.length()
	while i < n:
		while i < n and (source[i] == " " or source[i] == "\t" or source[i] == "\r"): i += 1
		if i >= n: break
		var c := source[i]
		if c == "\n":
			out.append(_token("newline", null, i))
			i += 1
			continue
		if _SINGLE.has(c):
			out.append(_token(_SINGLE[c], null, i))
			i += 1
			continue
		if _PAIRED.has(c):
			var double := i + 1 < n and source[i + 1] == "="
			out.append(_token(_PAIRED[c][1 if double else 0], null, i))
			i += 2 if double else 1
			continue
		if c == "&" or c == "|":
			out.append(_token("and" if c == "&" else "or", null, i))
			i += 2 if i + 1 < n and source[i + 1] == c else 1
			continue
		if c == "#" or (c == "/" and i + 1 < n and source[i + 1] == "/"):
			while i < n and source[i] != "\n": i += 1
			continue
		if c == "/":
			out.append(_token("slash", null, i))
			i += 1
			continue
		if c == "\"":
			var start := i
			i += 1
			var closed := false
			while i < n:
				if source[i] == "\\": i += 2
				elif source[i] == "\"":
					i += 1
					closed = true
					break
				else: i += 1
			var raw := source.substr(start, mini(i, n) - start)
			out.append(_token("str", _json_string(raw if closed else raw + "\""), start))
			continue
		if c == "'":
			var start := i
			i += 1
			var value := ""
			while i < n:
				if source[i] == "\\":
					i += 1
					if i < n:
						var escaped := source[i]
						if escaped == "n": value += "\n"
						elif escaped == "t": value += "\t"
						else: value += escaped
						i += 1
				elif source[i] == "'":
					i += 1
					break
				else:
					value += source[i]
					i += 1
			out.append(_token("str", value, start))
			continue
		if c == "-":
			var previous: String = out.back().t if not out.is_empty() else ""
			if VALUE_TOKENS.has(previous) or not (i + 1 < n and _is_digit(source[i + 1])):
				out.append(_token("minus", null, i))
				i += 1
				continue
		if _is_digit(c) or c == "-":
			var start := i
			if c == "-": i += 1
			while i < n and _is_digit(source[i]): i += 1
			if i + 1 < n and source[i] == "." and _is_digit(source[i + 1]):
				i += 1
				while i < n and _is_digit(source[i]): i += 1
			if i < n and (source[i] == "e" or source[i] == "E"):
				i += 1
				if i < n and (source[i] == "+" or source[i] == "-"): i += 1
				while i < n and _is_digit(source[i]): i += 1
			out.append(_token("num", _number(source.substr(start, i - start)), start))
			continue
		if c == "$" and i + 1 < n and _is_ident_start(source[i + 1]):
			var start := i
			i += 2
			while i < n and _is_ident(source[i]): i += 1
			out.append(_token("state", source.substr(start, i - start), start))
			continue
		if _is_ident_start(c):
			var start := i
			i += 1
			while i < n and _is_ident(source[i]): i += 1
			var word := source.substr(start, i - start)
			if word == "true" or word == "false" or word == "null":
				out.append(_token(word, null, start))
			else:
				out.append(_token("type" if c >= "A" and c <= "Z" else "ident", word, start))
			continue
		if c == "@" and i + 1 < n and _is_ident_start(source[i + 1]):
			var start := i
			i += 1
			while i < n and _is_ident(source[i]): i += 1
			out.append(_token("at", source.substr(start + 1, i - start - 1), start))
			continue
		i += 1
	out.append(_token("eof", null, n))
	return out


## Split tokens into `name = expression` statements at newlines outside brackets (a newline followed by
## `?` continues a ternary). Lines that are not statements are skipped.
static func split_statements(tokens: Array[Dictionary], source: String = "") -> Array[Dictionary]:
	var statements: Array[Dictionary] = []
	var pos := 0
	while pos < tokens.size():
		while pos < tokens.size() and tokens[pos].t == "newline": pos += 1
		if pos >= tokens.size() or tokens[pos].t == "eof": break
		var head := tokens[pos]
		if not ["ident", "type", "state"].has(head.t) or pos + 1 >= tokens.size() or tokens[pos + 1].t != "equals":
			while pos < tokens.size() and not ["newline", "eof"].has(tokens[pos].t): pos += 1
			continue
		pos += 2
		var expression: Array[Dictionary] = []
		var depth := 0
		var ternary := 0
		while pos < tokens.size() and tokens[pos].t != "eof":
			var kind: String = tokens[pos].t
			if kind == "newline" and depth <= 0 and ternary <= 0:
				var peek := pos + 1
				while peek < tokens.size() and tokens[peek].t == "newline": peek += 1
				if peek < tokens.size() and tokens[peek].t == "question":
					pos += 1
					continue
				break
			if kind == "newline":
				pos += 1
				continue
			if ["lparen", "lbrack", "lbrace"].has(kind): depth += 1
			elif ["rparen", "rbrack", "rbrace"].has(kind) and depth > 0: depth -= 1
			elif kind == "question" and depth == 0: ternary += 1
			elif kind == "colon" and depth == 0 and ternary > 0: ternary -= 1
			expression.append(tokens[pos])
			pos += 1
		if not expression.is_empty():
			var end: int = tokens[pos].start if pos < tokens.size() else source.length()
			statements.append({"id": head.v, "id_type": head.t, "tokens": expression, "start": head.start, "end": end, "raw": source.substr(head.start, end - head.start).strip_edges() if not source.is_empty() else ""})
	return statements


## A double-quoted string token's value: JSON.parse of its text, or the raw text without its quotes when
## that text is not valid JSON (an unknown escape, a raw control character, an escaped closing quote).
static func _json_string(text: String) -> String:
	var value := ""
	var last := text.length() - 1 # index of the closing quote
	var valid := last >= 1 and text[last] == "\""
	var i := 1
	while valid and i < last:
		var c := text[i]
		if c == "\"" or text.unicode_at(i) < 0x20:
			valid = false
		elif c != "\\":
			value += c
			i += 1
		elif i + 1 >= last:
			valid = false
		else:
			var escaped := text[i + 1]
			i += 2
			match escaped:
				"\"", "\\", "/": value += escaped
				"b": value += "\b"
				"f": value += "\f"
				"n": value += "\n"
				"r": value += "\r"
				"t": value += "\t"
				"u":
					var unit := _hex4(text, i, last)
					if unit < 0:
						valid = false
					else:
						i += 4
						if unit >= 0xD800 and unit <= 0xDBFF and text.substr(i, 2) == "\\u":
							var low := _hex4(text, i + 2, last)
							if low >= 0xDC00 and low <= 0xDFFF:
								unit = 0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00)
								i += 6
						value += String.chr(unit)
				_: valid = false
	if valid: return value
	var stripped := text.substr(1) if text.begins_with("\"") else text
	return stripped.substr(0, stripped.length() - 1) if stripped.ends_with("\"") else stripped


## Four hex digits at `at` that end before `limit`, or -1.
static func _hex4(text: String, at: int, limit: int) -> int:
	if at + 4 > limit: return -1
	var hex := text.substr(at, 4)
	for c in hex:
		if not ((c >= "0" and c <= "9") or (c >= "a" and c <= "f") or (c >= "A" and c <= "F")): return -1
	return hex.hex_to_int()


## JavaScript's `+text` for a number token: NaN for an incomplete exponent such as `1e`.
static func _number(raw: String) -> Variant:
	if not _is_digit(raw[raw.length() - 1]): return NAN
	if raw.contains(".") or raw.contains("e") or raw.contains("E") or raw.length() > 15: return raw.to_float()
	return raw.to_int()


static func _block_starts_program(block: String) -> bool:
	if _leading_comments == null: _leading_comments = RegEx.create_from_string("^(\\s*(//|#)[^\\n]*\\n)+")
	return starts_statement(_leading_comments.sub(block, ""))


static func _scan_code(line: String, scan: Array) -> void:
	var i := 0
	while i < line.length():
		var c := line[i]
		if scan[0]:
			if c == "\\": i += 1
			elif c == "\"": scan[0] = false
		elif c == "\"": scan[0] = true
		elif c == "(" or c == "[" or c == "{": scan[1] += 1
		elif (c == ")" or c == "]" or c == "}") and scan[1] > 0: scan[1] -= 1
		i += 1


static func _token(kind: String, value: Variant, start: int) -> Dictionary:
	return {"t": kind, "v": value, "start": start}


static func _is_digit(c: String) -> bool:
	return c >= "0" and c <= "9"


static func _is_ident_start(c: String) -> bool:
	return c == "_" or (c >= "a" and c <= "z") or (c >= "A" and c <= "Z")


static func _is_ident(c: String) -> bool:
	return _is_ident_start(c) or _is_digit(c)
