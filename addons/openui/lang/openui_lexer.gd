class_name OpenUILexer
extends RefCounted

## Source preparation and tokenization for OpenUI Lang 1.0.

const VALUE_TOKENS: Array[String] = [
	"num", "str", "ident", "type", "rparen", "rbrack", "true", "false", "null", "state", "at"
]


static func preprocess(source: String) -> String:
	return _strip_comments(strip_fences(source.strip_edges())).strip_edges()


static func strip_fences(source: String) -> String:
	if not source.contains("```"):
		return source
	var blocks: Array[String] = []
	var outside: Array[String] = []
	var body: Array[String] = []
	var in_fence := false
	var script := false
	var string_open := false
	var depth := 0
	for line in source.split("\n", true):
		var is_fence := false
		var tag := ""
		var rest := ""
		if not string_open:
			var trimmed := line.strip_edges()
			if trimmed.begins_with("```"):
				is_fence = true
				var after := trimmed.substr(3).strip_edges()
				var space := after.find(" ")
				if space < 0:
					tag = after
				else:
					tag = after.substr(0, space)
					rest = after.substr(space + 1).strip_edges()
		if not is_fence:
			if not script:
				if in_fence:
					body.append(line)
				else:
					outside.append(line)
			if in_fence or depth > 0 or _starts_statement(line):
				var state := _scan_code(line, string_open, depth)
				string_open = state[0]
				depth = state[1]
			continue
		depth = 0
		if in_fence:
			if not script:
				blocks.append("\n".join(body))
			body.clear()
			in_fence = false
			script = false
			continue
		if rest.contains("```"):
			continue
		in_fence = true
		script = tag.to_lower() == "openui-js"
		body.clear()
		if _starts_statement(rest):
			body.append(rest)
		elif not tag.is_empty() and rest.begins_with("="):
			body.append(tag + " " + rest)
	if in_fence and not script:
		blocks.append("\n".join(body))
	for block in blocks:
		if _block_starts_program(block):
			return "\n".join(blocks)
	for line in outside:
		if _starts_statement(line):
			return "\n".join(outside)
	var all_empty := true
	for block in blocks:
		if not block.strip_edges().is_empty():
			all_empty = false
	return "\n".join(outside) if all_empty else "\n".join(blocks)


static func auto_close(source: String) -> Dictionary:
	var stack: Array[String] = []
	var quote := ""
	var escaped := false
	for i in source.length():
		var c := source[i]
		if escaped:
			escaped = false
			continue
		if not quote.is_empty():
			if c == "\\":
				escaped = true
			elif c == quote:
				quote = ""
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
	var result := source
	if not quote.is_empty():
		if escaped:
			result += "\\"
		result += quote
	for i in range(stack.size() - 1, -1, -1):
		result += {"(": ")", "[": "]", "{": "}"}[stack[i]]
	return {"text": result, "incomplete": incomplete}


static func tokenize(source: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var i := 0
	while i < source.length():
		var c := source[i]
		if c == " " or c == "\t" or c == "\r":
			i += 1
			continue
		if c == "\n":
			out.append(_token("newline", null, i))
			i += 1
			continue
		var single := {"(": "lparen", ")": "rparen", "[": "lbrack", "]": "rbrack", "{": "lbrace", "}": "rbrace", ",": "comma", ":": "colon", ".": "dot", "?": "question", "+": "plus", "*": "star", "%": "percent"}
		if single.has(c):
			out.append(_token(single[c], null, i))
			i += 1
			continue
		if c == "=" or c == "!" or c == ">" or c == "<":
			var kind: String = {"=": "equals", "!": "not", ">": "gt", "<": "lt"}[c]
			if i + 1 < source.length() and source[i + 1] == "=":
				kind = {"=": "eq", "!": "neq", ">": "gte", "<": "lte"}[c]
				i += 1
			out.append(_token(kind, null, i))
			i += 1
			continue
		if c == "&" or c == "|":
			out.append(_token("and" if c == "&" else "or", null, i))
			if i + 1 < source.length() and source[i + 1] == c:
				i += 1
			i += 1
			continue
		if c == "/":
			out.append(_token("slash", null, i))
			i += 1
			continue
		if c == "\"" or c == "'":
			var parsed := _read_string(source, i, c)
			out.append(_token("str", parsed.value, i))
			i = parsed.end
			continue
		if c == "-":
			var previous: String = out.back().t if not out.is_empty() else ""
			var negative := i + 1 < source.length() and _is_digit(source[i + 1]) and not VALUE_TOKENS.has(previous)
			if not negative:
				out.append(_token("minus", null, i))
				i += 1
				continue
		if _is_digit(c) or (c == "-" and i + 1 < source.length() and _is_digit(source[i + 1])):
			var start := i
			if c == "-": i += 1
			while i < source.length() and _is_digit(source[i]): i += 1
			if i + 1 < source.length() and source[i] == "." and _is_digit(source[i + 1]):
				i += 1
				while i < source.length() and _is_digit(source[i]): i += 1
			if i < source.length() and (source[i] == "e" or source[i] == "E"):
				i += 1
				if i < source.length() and (source[i] == "+" or source[i] == "-"): i += 1
				while i < source.length() and _is_digit(source[i]): i += 1
			var raw := source.substr(start, i - start)
			var number: Variant = raw.to_float() if raw.contains(".") or raw.to_lower().contains("e") else raw.to_int()
			out.append(_token("num", number, start))
			continue
		if c == "$" and i + 1 < source.length() and _is_ident_start(source[i + 1]):
			var start := i
			i += 2
			while i < source.length() and _is_ident(source[i]): i += 1
			out.append(_token("state", source.substr(start, i - start), start))
			continue
		if c == "@" and i + 1 < source.length() and _is_ident_start(source[i + 1]):
			var start := i
			i += 2
			while i < source.length() and _is_ident(source[i]): i += 1
			out.append(_token("at", source.substr(start + 1, i - start - 1), start))
			continue
		if _is_ident_start(c):
			var start := i
			i += 1
			while i < source.length() and _is_ident(source[i]): i += 1
			var word := source.substr(start, i - start)
			if word == "true" or word == "false" or word == "null":
				out.append(_token(word, null, start))
			else:
				out.append(_token("type" if word[0] == word[0].to_upper() and word[0] != "_" else "ident", word, start))
			continue
		i += 1
	out.append(_token("eof", null, source.length()))
	return out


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


static func _strip_comments(source: String) -> String:
	var lines: Array[String] = []
	var quote := ""
	for line in source.split("\n", true):
		var cut := line.length()
		var i := 0
		while i < line.length():
			var c := line[i]
			if not quote.is_empty():
				if c == "\\": i += 1
				elif c == quote: quote = ""
			elif c == "\"" or c == "'": quote = c
			elif c == "#" or (c == "/" and i + 1 < line.length() and line[i + 1] == "/"):
				cut = i
				break
			i += 1
		lines.append(line.substr(0, cut).strip_edges(false, true))
	return "\n".join(lines)


static func _read_string(source: String, start: int, quote: String) -> Dictionary:
	var i := start + 1
	var value := ""
	while i < source.length():
		var c := source[i]
		if c == quote:
			return {"value": value, "end": i + 1}
		if c == "\\" and i + 1 < source.length():
			i += 1
			var escaped := source[i]
			if escaped == "n": value += "\n"
			elif escaped == "t": value += "\t"
			elif escaped == "r" and quote == "\"": value += "\r"
			elif escaped == "b" and quote == "\"": value += "\b"
			elif escaped == "f" and quote == "\"": value += "\f"
			elif escaped == "u" and quote == "\"" and i + 4 < source.length():
				var hex := source.substr(i + 1, 4)
				if hex.is_valid_hex_number():
					value += String.chr(hex.hex_to_int())
					i += 4
				else: value += escaped
			else: value += escaped
		else:
			value += c
		i += 1
	return {"value": value, "end": i}


static func _starts_statement(line: String) -> bool:
	var regex := RegEx.new()
	regex.compile("^\\s*\\$?[A-Za-z_]\\w*\\s*=(?!=)")
	return regex.search(line) != null


static func _block_starts_program(block: String) -> bool:
	for line in block.split("\n", true):
		var stripped := line.strip_edges()
		if stripped.is_empty() or stripped.begins_with("//") or stripped.begins_with("#"):
			continue
		return _starts_statement(line)
	return false


static func _scan_code(line: String, open: bool, depth: int) -> Array:
	var i := 0
	while i < line.length():
		var c := line[i]
		if open:
			if c == "\\": i += 1
			elif c == "\"": open = false
		elif c == "\"": open = true
		elif c == "(" or c == "[" or c == "{": depth += 1
		elif (c == ")" or c == "]" or c == "}") and depth > 0: depth -= 1
		i += 1
	return [open, depth]


static func _token(kind: String, value: Variant, start: int) -> Dictionary:
	return {"t": kind, "v": value, "start": start}


static func _is_digit(c: String) -> bool:
	return c >= "0" and c <= "9"


static func _is_ident_start(c: String) -> bool:
	return c == "_" or (c >= "a" and c <= "z") or (c >= "A" and c <= "Z")


static func _is_ident(c: String) -> bool:
	return _is_ident_start(c) or _is_digit(c)
