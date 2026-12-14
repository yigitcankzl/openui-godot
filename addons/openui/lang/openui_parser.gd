class_name OpenUIParser
extends RefCounted

## Full OpenUI Lang expression and statement parser, a port of @openuidev/lang-core 1.3.0's Pratt parser
## (src/parser/expressions.ts). AST nodes are dictionaries with a compact `k` discriminator so they remain
## easy to inspect in Godot: lit, state, ref, array, object, binary, unary, ternary, member, index, assign and
## call ({name, args, at}; `at` marks an `@Name(...)` call).

## Built-in functions.
const BUILTINS: Array[String] = ["Count", "First", "Last", "Sum", "Avg", "Min", "Max", "Filter", "Sort", "Round", "Abs", "Floor", "Ceil", "Each"]
## Built-in action steps, and Action([...]) which groups them.
const STEPS: Array[String] = ["Run", "ToAssistant", "OpenUrl", "Set", "Reset", "Action"]
## Statement-level calls: never components, never inline values.
const RESERVED: Array[String] = ["Query", "Mutation"]


class ExpressionParser:
	var tokens: Array[Dictionary]
	var pos := 0

	func _init(input: Array[Dictionary]) -> void:
		tokens = input

	func parse(minimum := 0) -> Dictionary:
		var left := _prefix()
		while _precedence(_current().t) > minimum:
			left = _infix(left)
		return left

	func _prefix() -> Dictionary:
		var token := _current()
		match token.t:
			"str": _advance(); return {"k": "lit", "v": token.v}
			"num": _advance(); return {"k": "lit", "v": token.v}
			"true": _advance(); return {"k": "lit", "v": true}
			"false": _advance(); return {"k": "lit", "v": false}
			"null": _advance(); return {"k": "lit", "v": null}
			"lbrack": return _array()
			"lbrace": return _object()
			"state":
				_advance()
				if _current().t == "equals":
					_advance()
					return {"k": "assign", "target": token.v, "value": parse()}
				return {"k": "state", "n": token.v}
			"type":
				if _peek().t == "lparen" and (not OpenUIParser.is_builtin(token.v) or token.v == "Action"):
					return _call(false)
				_advance()
				return {"k": "ref", "n": token.v}
			"at":
				if _peek().t == "lparen": return _call(true)
				_advance()
				return {"k": "ref", "n": token.v}
			"ident": _advance(); return {"k": "ref", "n": token.v}
			"not": _advance(); return {"k": "unary", "op": "!", "value": parse(8)}
			"minus": _advance(); return {"k": "unary", "op": "-", "value": parse(8)}
			"lparen":
				_advance()
				var value := parse()
				_eat("rparen")
				return value
		_advance()
		return {"k": "lit", "v": null}

	func _infix(left: Dictionary) -> Dictionary:
		var token := _current()
		var operators := {"or": "||", "and": "&&", "eq": "==", "neq": "!=", "gt": ">", "lt": "<", "gte": ">=", "lte": "<=", "plus": "+", "minus": "-", "star": "*", "slash": "/", "percent": "%"}
		if operators.has(token.t):
			var precedence := _precedence(token.t)
			_advance()
			return {"k": "binary", "op": operators[token.t], "left": left, "right": parse(precedence)}
		if token.t == "question":
			_advance()
			var yes := parse()
			_eat("colon")
			return {"k": "ternary", "condition": left, "yes": yes, "no": parse()}
		if token.t == "dot":
			_advance()
			var field := _current()
			_advance()
			var name := str(field.v)
			if field.t == "state": name = name.trim_prefix("$")
			if not ["ident", "type", "str", "num", "state"].has(field.t): name = "?"
			return {"k": "member", "object": left, "field": name}
		if token.t == "lbrack":
			_advance()
			var index := parse()
			_eat("rbrack")
			return {"k": "index", "object": left, "index": index}
		return left

	func _call(at_call: bool) -> Dictionary:
		var name: String = _current().v
		_advance()
		_eat("lparen")
		var args: Array[Dictionary] = []
		while not ["rparen", "eof"].has(_current().t):
			var before := pos
			args.append(parse())
			if _current().t == "comma": _advance()
			if pos == before: _advance()
		_eat("rparen")
		return {"k": "call", "name": name, "args": args, "at": at_call}

	func _array() -> Dictionary:
		_advance()
		var values: Array[Dictionary] = []
		while not ["rbrack", "eof"].has(_current().t):
			var before := pos
			values.append(parse())
			if _current().t == "comma": _advance()
			if pos == before: _advance()
		_eat("rbrack")
		return {"k": "array", "values": values}

	func _object() -> Dictionary:
		_advance()
		var values := {}
		while not ["rbrace", "eof"].has(_current().t):
			var key := _current()
			_advance()
			var name := str(key.v)
			if key.t == "state": name = name.trim_prefix("$")
			if not ["ident", "type", "str", "num", "state"].has(key.t): name = "?"
			_eat("colon")
			values[name] = parse()
			if _current().t == "comma": _advance()
		_eat("rbrace")
		return {"k": "object", "values": values}

	func _precedence(kind: String) -> int:
		if kind == "question": return 1
		if kind == "or": return 2
		if kind == "and": return 3
		if kind == "eq" or kind == "neq": return 4
		if ["gt", "lt", "gte", "lte"].has(kind): return 5
		if kind == "plus" or kind == "minus": return 6
		if ["star", "slash", "percent"].has(kind): return 7
		if kind == "dot" or kind == "lbrack": return 9
		return 0

	func _current() -> Dictionary:
		return tokens[pos] if pos < tokens.size() else {"t": "eof", "v": null}

	func _peek() -> Dictionary:
		return tokens[pos + 1] if pos + 1 < tokens.size() else {"t": "eof", "v": null}

	func _advance() -> void: pos += 1
	func _eat(kind: String) -> void:
		if _current().t == kind: _advance()


## True for a built-in function, step, or Action (never a component).
static func is_builtin(name: String) -> bool:
	return BUILTINS.has(name) or STEPS.has(name)


static func parse_expression(tokens: Array[Dictionary]) -> Dictionary:
	return ExpressionParser.new(tokens).parse()


static func parse(source: String) -> Dictionary:
	var clean := OpenUILexer.preprocess(source)
	if clean.is_empty():
		return {"source": clean, "statements": [], "incomplete": true}
	var closed := OpenUILexer.auto_close(clean)
	return {"source": clean, "statements": parse_statements(closed.text), "incomplete": closed.incomplete}


## The statements of already cleaned text, as written (no auto-closing): `{id, kind, expr, raw}` with kind
## value, state, query or mutation.
static func parse_statements(text: String) -> Array[Dictionary]:
	var statements: Array[Dictionary] = []
	for raw in OpenUILexer.split_statements(OpenUILexer.tokenize(text), text):
		var expression := parse_expression(raw.tokens)
		var kind := "value"
		if expression.k == "call" and RESERVED.has(expression.name): kind = str(expression.name).to_lower()
		elif raw.id_type == "state": kind = "state"
		statements.append({"id": raw.id, "kind": kind, "expr": expression, "raw": raw.raw})
	return statements


static func collect_refs(node: Variant, refs: Dictionary, states: Dictionary = {}) -> void:
	if not node is Dictionary or not node.has("k"):
		return
	match node.k:
		"ref": refs[node.n] = true
		"state": states[node.n] = true
		"array":
			for value in node.values: collect_refs(value, refs, states)
		"object":
			for value in node.values.values(): collect_refs(value, refs, states)
		"call":
			for value in node.args: collect_refs(value, refs, states)
		"binary": collect_refs(node.left, refs, states); collect_refs(node.right, refs, states)
		"unary": collect_refs(node.value, refs, states)
		"ternary": collect_refs(node.condition, refs, states); collect_refs(node.yes, refs, states); collect_refs(node.no, refs, states)
		"member": collect_refs(node.object, refs, states)
		"index": collect_refs(node.object, refs, states); collect_refs(node.index, refs, states)
		"assign": states[node.target] = true; collect_refs(node.value, refs, states)


static func merge(existing: String, patch: String) -> Dictionary:
	var old: Array = parse(existing).statements
	var changes: Array = parse(OpenUILexer.strip_fences(patch)).statements
	if changes.is_empty():
		return {"text": existing, "statements": _ids(old)}
	var order: Array[String] = []
	var by_id := {}
	var asts := {}
	for statement in old:
		if not by_id.has(statement.id): order.append(statement.id)
		by_id[statement.id] = statement.raw
		asts[statement.id] = statement.expr
	for statement in changes:
		if statement.expr.k == "lit" and statement.expr.v == null:
			by_id.erase(statement.id)
			asts.erase(statement.id)
			order.erase(statement.id)
			continue
		if not by_id.has(statement.id): order.append(statement.id)
		by_id[statement.id] = statement.raw
		asts[statement.id] = statement.expr
	if asts.has("root"):
		var reachable := {"root": true}
		var queue: Array[String] = ["root"]
		while not queue.is_empty():
			var current := queue.pop_back()
			var refs := {}
			collect_refs(asts.get(current), refs)
			for ref in refs:
				if asts.has(ref) and not reachable.has(ref):
					reachable[ref] = true
					queue.append(ref)
		for id in order.duplicate():
			if not id.begins_with("$") and not reachable.has(id):
				order.erase(id)
				by_id.erase(id)
	var lines: Array[String] = []
	for id in order:
		if by_id.has(id): lines.append(by_id[id])
	return {"text": "\n".join(lines), "statements": order}


static func _ids(statements: Array) -> Array[String]:
	var result: Array[String] = []
	for statement in statements: result.append(statement.id)
	return result
