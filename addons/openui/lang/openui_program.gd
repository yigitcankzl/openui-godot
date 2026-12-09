class_name OpenUIProgram
extends RefCounted

## Public OpenUI Lang API:
## - `OpenUIProgram.new(library_spec, functions)` loads a LibrarySpec JSON.
## - `parse(text)` parses and evaluates a complete program.
## - `merge(existing, patch)` applies the section 7 incremental-edit rules.
## - `serialize_root(root)` serializes an evaluated component tree.
## Use OpenUIStreamParser for `push(chunk)`, `end()`, and `result()`.


class MissingValue:
	extends RefCounted


var library: OpenUILibrary
var state: Dictionary = {}
# States referenced before their `$x = ...` line streamed in; their real default still applies once it arrives.
var _implicit_states: Dictionary = {}
var _statements: Dictionary = {}
var _statement_order: Array[String] = []
var _errors: Array[Dictionary] = []
var _unresolved: Array[String] = []
var _current_statement := ""
var _scope: Array[Dictionary] = []
var _state_default_mode := false
var _include_provenance := false
var runtime_values: Dictionary = {}


func _init(library_spec: Dictionary, functions: Dictionary = {}, include_provenance := false) -> void:
	library = OpenUILibrary.new(library_spec, functions)
	_include_provenance = include_provenance


func parse(text: String) -> Dictionary:
	_errors.clear()
	_unresolved.clear()
	_statements.clear()
	_statement_order.clear()
	var parsed := OpenUIParser.parse(text)
	for statement in parsed.statements:
		if not _statements.has(statement.id):
			_statement_order.append(statement.id)
		_statements[statement.id] = statement
	_initialize_state(parsed.statements)
	var entry := _pick_entry()
	var root: Variant = null
	if not entry.is_empty():
		_current_statement = entry
		var rendered := _resolve_statement(entry, [])
		if rendered is Dictionary and rendered.has("type") and rendered.has("props"):
			root = rendered
		else:
			_add_error("no-root", "runtime")
	else:
		_add_error("no-root")
	if not entry.is_empty() and entry != "root":
		_add_error("no-root", "parser", "", "", "", true)
	var orphans := _find_orphans(entry)
	_current_statement = ""
	var summaries: Array[Dictionary] = []
	for error in _errors:
		var summary := {"code": error.code}
		if error.has("statementId") and not str(error.statementId).is_empty():
			summary.statementId = error.statementId
		summaries.append(summary)
	return {
		"root": root,
		"errors": summaries,
		"errorObjects": _errors.duplicate(true),
		"unresolved": _unresolved.duplicate(),
		"orphans": orphans,
		"incomplete": parsed.incomplete,
		"state": state.duplicate(true),
		"statements": _statement_order.duplicate(),
	}


func merge(existing: String, patch: String) -> Dictionary:
	return OpenUIParser.merge(existing, patch)


func _initialize_state(statements: Array) -> void:
	var all_states := {}
	for statement in statements:
		OpenUIParser.collect_refs(statement.expr, {}, all_states)
	for statement in statements:
		if statement.kind != "state": continue
		_current_statement = statement.id
		if not state.has(statement.id) or _implicit_states.has(statement.id):
			_implicit_states.erase(statement.id)
			_state_default_mode = true
			var value := _eval(statement.expr, false, [])
			_state_default_mode = false
			state[statement.id] = null if value is MissingValue else value
	for name in all_states:
		if not state.has(name): state[name] = null; _implicit_states[name] = true


func _pick_entry() -> String:
	if _statements.has("root"):
		return "root"
	if library.root_name.is_empty():
		return ""
	for id in _statement_order:
		var statement: Dictionary = _statements[id]
		if statement.kind == "value" and statement.expr.k == "call" and statement.expr.name == library.root_name:
			return id
	return ""


func _resolve_statement(id: String, visiting: Array[String]) -> Variant:
	if not _statements.has(id):
		_unresolve(id)
		return MissingValue.new()
	if visiting.has(id):
		_unresolve(id)
		return MissingValue.new()
	var statement: Dictionary = _statements[id]
	if statement.kind == "query":
		if runtime_values.has(id): return runtime_values[id]
		return _query_default(statement.expr, visiting)
	if statement.kind == "mutation":
		if runtime_values.has(id): return runtime_values[id]
		return {"status": "idle", "data": null, "error": null}
	var previous := _current_statement
	_current_statement = id
	var next := visiting.duplicate()
	next.append(id)
	var value := _eval(statement.expr, false, next)
	_current_statement = previous
	return value


func _eval(node: Dictionary, value_position: bool = false, visiting: Array[String] = []) -> Variant:
	match node.k:
		"lit": return node.v
		"state": return state.get(node.n)
		"ref":
			for scope in _scope:
				if scope.has(node.n): return scope[node.n]
			return _resolve_statement(node.n, visiting)
		"array":
			var array: Array = []
			for child in node.values:
				var value := _eval(child, true, visiting)
				if not value is MissingValue: array.append(value)
			return array
		"object":
			var object := {}
			for key in node.values:
				var value := _eval(node.values[key], false, visiting)
				object[key] = null if value is MissingValue else value
			return object
		"binary": return _binary(node, visiting)
		"unary":
			var value := _eval(node.value, false, visiting)
			return not _truthy(value) if node.op == "!" else -_number(value)
		"ternary":
			return _eval(node.yes if _truthy(_eval(node.condition, false, visiting)) else node.no, false, visiting)
		"member":
			return _member(_eval(node.object, false, visiting), node.field)
		"index":
			var object := _eval(node.object, false, visiting)
			var index := _eval(node.index, false, visiting)
			if object == null or index == null or object is MissingValue: return null
			if object is Array:
				var position := int(_number(index))
				return object[position] if position >= 0 and position < object.size() else null
			if object is Dictionary: return object.get(str(index))
			return null
		"assign": return {"$binding": node.target}
		"call": return _call(node, value_position, visiting)
	return null


func _call(node: Dictionary, value_position: bool, visiting: Array[String]) -> Variant:
	var name: String = node.name
	if name == "Query" or name == "Mutation":
		if value_position: _add_error("inline-reserved")
		return MissingValue.new() if value_position else null
	if OpenUIParser.BUILTINS.has(name):
		return _builtin(name, node.args, visiting)
	if name == "Action" or _is_action(name):
		if _state_default_mode: return null
		return _action(name, node.args, visiting)
	if node.at:
		if library.functions.has(name):
			if _state_default_mode: return null
			return _custom_function(name, node, visiting)
		_add_error("unknown-function", "parser", name)
		return null
	return _component(node, visiting)


func _component(node: Dictionary, visiting: Array[String]) -> Variant:
	var name: String = node.name
	if not library.components.has(name):
		_add_error("unknown-component", "parser", name)
		return MissingValue.new()
	var definition: Dictionary = library.components[name]
	var params: Array = definition.params
	var props := {}
	if node.args.size() > params.size():
		_add_error("excess-args", "parser", name)
	for i in mini(node.args.size(), params.size()):
		var param: Dictionary = params[i]
		var argument: Dictionary = node.args[i]
		if argument.k == "lit" and argument.v == null:
			if param.required:
				_add_error("null-required", "parser", name, "/" + param.name)
				return MissingValue.new()
			continue
		var value: Variant
		if argument.k == "state" and definition.bindable.has(param.name):
			props[param.name] = {"$binding": argument.n}
			continue
		else:
			value = _eval(argument, true, visiting)
		if value is MissingValue:
			continue
		if value == null:
			if param.required:
				_add_error("null-required", "parser", name, "/" + param.name)
				return MissingValue.new()
			continue
		var checked := _validate_schema(value, param.schema, name, "/" + param.name, argument)
		if not checked.valid:
			if param.has_default: props[param.name] = param.default
			elif param.required: return MissingValue.new()
			continue
		if checked.value != null:
			props[param.name] = checked.value
	for param in params:
		if param.required and not props.has(param.name):
			if param.has_default:
				props[param.name] = param.default
			else:
				_add_error("missing-required", "parser", name, "/" + param.name)
				return MissingValue.new()
	var component := {"type": name, "props": props}
	if _include_provenance and not _current_statement.is_empty():
		component["statementId"] = _current_statement
	return component


func runtime_calls(kind: String) -> Array[Dictionary]:
	var calls: Array[Dictionary] = []
	for id in _statement_order:
		var statement: Dictionary = _statements[id]
		if statement.kind != kind: continue
		var args: Array = statement.expr.args
		calls.append({
			"statementId": id,
			"tool": str(_eval(args[0])) if not args.is_empty() else "",
			"args": _eval(args[1]) if args.size() > 1 else {},
			"refresh": float(_eval(args[3])) if kind == "query" and args.size() > 3 else 0.0,
		})
	return calls


func _validate_schema(value: Variant, schema: Dictionary, component: String, path: String, ast: Dictionary = {}) -> Dictionary:
	if schema.is_empty(): return {"valid": true, "value": value}
	if schema.has("enum") and not schema.enum.has(value):
		_add_error("type-mismatch", "parser", component, path)
		return {"valid": false, "value": null}
	var type := str(schema.get("type", ""))
	if type == "array":
		if not value is Array or (not ast.is_empty() and ast.k == "call" and value is Dictionary):
			_add_error("type-mismatch", "parser", component, path)
			return {"valid": false, "value": null}
		var output: Array = []
		var item_schema: Dictionary = schema.get("items", {})
		for item in value:
			if item == null:
				output.append(null)
			elif library.is_component_slot(item_schema):
				if item is Dictionary and item.has("type"):
					var required_type := library.ref_name(item_schema)
					if required_type.is_empty() or item_schema.has("anyOf") or item.type == required_type: output.append(item)
					else: _add_error("type-mismatch", "parser", component, path)
				else:
					_add_error("type-mismatch", "parser", component, path)
			else:
				output.append(item)
		return {"valid": true, "value": output}
	if library.is_component_slot(schema):
		if value is Dictionary and value.has("type"): return {"valid": true, "value": value}
		_add_error("type-mismatch", "parser", component, path)
		return {"valid": false, "value": null}
	var correct := true
	if type == "string": correct = value is String
	elif type == "number": correct = value is int or value is float
	elif type == "boolean": correct = value is bool
	elif type == "object": correct = value is Dictionary
	if not correct:
		_add_error("type-mismatch", "parser", component, path)
		return {"valid": false, "value": null}
	return {"valid": true, "value": value}


func _custom_function(name: String, node: Dictionary, visiting: Array[String]) -> Variant:
	var definition: Dictionary = library.functions[name]
	var params: Array = definition.params.params
	if node.args.size() > params.size(): _add_error("excess-args", "parser", name)
	var arguments := {}
	var invalid := false
	for i in params.size():
		var param: Dictionary = params[i]
		if i >= node.args.size():
			if param.required:
				_add_error("missing-required", "parser", name, "/" + param.name)
				invalid = true
			continue
		var ast: Dictionary = node.args[i]
		var value := _eval(ast, false, visiting)
		if value is MissingValue or value == null:
			if ast.k == "lit" and param.required:
				_add_error("null-required", "parser", name, "/" + param.name)
				invalid = true
			elif param.required:
				return null
			continue
		var before := _errors.size()
		var checked := _validate_schema(value, param.schema, name, "/" + param.name, ast)
		if not checked.valid:
			invalid = true
			if not _is_literal(ast) and _errors.size() > before:
				_errors[_errors.size() - 1].code = "runtime-error"
		else: arguments[param.name] = checked.value
	if invalid: return null
	var implementation: Variant = library.implementations.get(name)
	if not implementation is Callable or not implementation.is_valid():
		_add_error("runtime-error", "runtime", name)
		return null
	var result: Variant = implementation.call(arguments)
	var returns: Dictionary = definition.returns
	if not returns.is_empty():
		var checked := _validate_schema(result, returns, name, "/returns")
		if not checked.valid:
			_errors[_errors.size() - 1].code = "runtime-error"
			return null
	return result


func _builtin(name: String, args: Array, visiting: Array[String]) -> Variant:
	if name == "Each":
		if args.size() < 3: return []
		var values := _eval(args[0], false, visiting)
		if not values is Array: return []
		var variable := str(args[1].get("n", args[1].get("v", "")))
		var result: Array = []
		for value in values:
			_scope.push_front({variable: value})
			var item := _eval(args[2], false, visiting)
			if not item is MissingValue: result.append(item)
			_scope.pop_front()
		return result
	var values: Array = []
	for arg in args: values.append(_eval(arg, false, visiting))
	var array: Variant = values[0] if not values.is_empty() else null
	match name:
		"Count": return array.size() if array is Array else 0
		"First": return array[0] if array is Array and not array.is_empty() else null
		"Last": return array.back() if array is Array and not array.is_empty() else null
		"Sum": return _sum(array)
		"Avg": return _sum(array) / array.size() if array is Array and not array.is_empty() else 0
		"Min": return _minmax(array, true)
		"Max": return _minmax(array, false)
		"Filter": return _filter(values)
		"Sort": return _sort(values)
		"Round": return _elementwise(array, "round", values[1] if values.size() > 1 else 0)
		"Abs": return _elementwise(array, "abs")
		"Floor": return _elementwise(array, "floor")
		"Ceil": return _elementwise(array, "ceil")
	return null


func _action(name: String, args: Array, visiting: Array[String]) -> Dictionary:
	if name == "Action":
		var plans := _eval(args[0], false, visiting) if not args.is_empty() else []
		var actions: Array = []
		if plans is Array:
			for plan in plans:
				if plan is Dictionary and plan.has("actions"): actions.append_array(plan.actions)
		return {"actions": actions}
	var action_args: Array = []
	if name == "Set":
		if args.size() >= 2 and args[0].k == "state": action_args = [args[0].n, _eval(args[1], false, visiting)]
	elif name == "Reset":
		for arg in args:
			if arg.k == "state": action_args.append(arg.n)
	elif name == "Run":
		if not args.is_empty() and args[0].k == "ref": action_args = [args[0].n]
	elif name == "ToAssistant" or name == "OpenUrl":
		for arg in args: action_args.append(_eval(arg, false, visiting))
	elif library.actions.has(name):
		var params: Array = library.actions[name].params.params
		for i in mini(args.size(), params.size()): action_args.append(_eval(args[i], false, visiting))
	return {"actions": [{"action": name, "args": action_args}]}


func _is_action(name: String) -> bool:
	return ["Set", "Reset", "Run", "ToAssistant", "OpenUrl"].has(name) or library.actions.has(name)


func _binary(node: Dictionary, visiting: Array[String]) -> Variant:
	var left := _eval(node.left, false, visiting)
	if node.op == "&&": return _eval(node.right, false, visiting) if _truthy(left) else left
	if node.op == "||": return left if _truthy(left) else _eval(node.right, false, visiting)
	var right := _eval(node.right, false, visiting)
	match node.op:
		"+":
			if left is String or right is String: return _string(left) + _string(right)
			return _number(left) + _number(right)
		"-": return _number(left) - _number(right)
		"*": return _number(left) * _number(right)
		"/": return 0 if _number(right) == 0 else _number(left) / _number(right)
		"%": return 0 if _number(right) == 0 else fmod(_number(left), _number(right))
		"==": return _loose_equal(left, right)
		"!=": return not _loose_equal(left, right)
		">": return _number(left) > _number(right)
		"<": return _number(left) < _number(right)
		">=": return _number(left) >= _number(right)
		"<=": return _number(left) <= _number(right)
	return null


func _query_default(call: Dictionary, visiting: Array[String]) -> Variant:
	return _eval(call.args[2], false, visiting) if call.args.size() > 2 else null


func _member(object: Variant, field: String) -> Variant:
	if object == null or object is MissingValue: return null
	if object is Array:
		if field == "length": return object.size()
		var values: Array = []
		for item in object:
			if item is Dictionary:
				values.append(item.get(field))
			elif item is Array and field.is_valid_int():
				var index := field.to_int()
				values.append(item[index] if index >= 0 and index < item.size() else null)
			else:
				values.append(null)
		return values
	if object is Dictionary: return object.get(field)
	return null


func _find_orphans(entry: String) -> Array[String]:
	if entry.is_empty(): return []
	var reachable := {entry: true}
	var queue: Array[String] = [entry]
	for id in _statement_order:
		if _statements[id].kind == "query" or _statements[id].kind == "mutation":
			if not reachable.has(id): reachable[id] = true; queue.append(id)
	while not queue.is_empty():
		var current := queue.pop_back()
		var refs := {}
		OpenUIParser.collect_refs(_statements[current].expr, refs)
		for ref in refs:
			if _statements.has(ref) and not reachable.has(ref): reachable[ref] = true; queue.append(ref)
	var result: Array[String] = []
	for id in _statement_order:
		if _statements[id].kind == "value" and id != entry and not reachable.has(id): result.append(id)
	return result


func _add_error(code: String, source: String = "parser", component: String = "", path: String = "", statement_id: String = "", warning := false) -> void:
	var error := {"source": source, "code": code, "message": code}
	var id := statement_id if not statement_id.is_empty() else _current_statement
	if not id.is_empty(): error.statementId = id
	if not component.is_empty(): error.component = component
	if not path.is_empty(): error.path = path
	if warning: error.severity = "warning"
	_errors.append(error)


func _unresolve(name: String) -> void:
	if not _unresolved.has(name): _unresolved.append(name)


func _number(value: Variant) -> float:
	if value is int or value is float: return float(value)
	if value is bool: return 1.0 if value else 0.0
	if value is String:
		var text: String = value.strip_edges()
		if text.is_empty(): return 0.0
		if text.is_valid_float() or text.is_valid_int(): return text.to_float()
	return 0.0


func _string(value: Variant) -> String:
	if value == null or value is MissingValue: return ""
	if value is bool: return "true" if value else "false"
	if value is float and value == floor(value): return str(int(value))
	return str(value)


func _truthy(value: Variant) -> bool:
	if value == null or value is MissingValue: return false
	if value is bool: return value
	if value is int or value is float: return value != 0
	if value is String: return not value.is_empty()
	return true


func _loose_equal(left: Variant, right: Variant) -> bool:
	if left == null or right == null: return left == null and right == null
	if typeof(left) == typeof(right): return left == right
	if left is bool or right is bool: return _number(left) == _number(right)
	if (left is String and (right is int or right is float)) or (right is String and (left is int or left is float)):
		return _number(left) == _number(right)
	return false


func _sum(value: Variant) -> float:
	var total := 0.0
	if value is Array:
		for item in value: total += _number(item)
	return total


func _minmax(value: Variant, minimum: bool) -> float:
	if not value is Array or value.is_empty(): return 0.0
	var result := _number(value[0])
	for item in value:
		result = minf(result, _number(item)) if minimum else maxf(result, _number(item))
	return result


func _field(value: Variant, path: String) -> Variant:
	var current := value
	if path.is_empty(): return value
	for part in path.split("."):
		if not current is Dictionary: return null
		current = current.get(part)
	return current


func _filter(values: Array) -> Array:
	var input: Variant = values[0] if not values.is_empty() else null
	if not input is Array: return []
	var field := str(values[1]) if values.size() > 1 else ""
	var op := str(values[2]) if values.size() > 2 else "=="
	var target: Variant = values[3] if values.size() > 3 else null
	var result: Array = []
	for item in input:
		var value := _field(item, field)
		var keep := false
		match op:
			"==": keep = _loose_equal(value, target)
			"!=": keep = not _loose_equal(value, target)
			">": keep = _number(value) > _number(target)
			"<": keep = _number(value) < _number(target)
			">=": keep = _number(value) >= _number(target)
			"<=": keep = _number(value) <= _number(target)
			"contains": keep = _string(value).contains(_string(target))
		if keep: result.append(item)
	return result


func _sort(values: Array) -> Variant:
	var input: Variant = values[0] if not values.is_empty() else null
	if not input is Array: return input
	var field := str(values[1]) if values.size() > 1 else ""
	var descending: bool = values.size() > 2 and values[2] is String and values[2] == "desc"
	var decorated: Array = []
	for i in input.size(): decorated.append({"value": input[i], "index": i})
	decorated.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var av := _field(a.value, field)
		var bv := _field(b.value, field)
		var comparison := _compare(av, bv)
		if comparison == 0: return a.index < b.index
		return comparison > 0 if descending else comparison < 0)
	var result: Array = []
	for item in decorated: result.append(item.value)
	return result


func _compare(a: Variant, b: Variant) -> int:
	var an: bool = a is int or a is float or (a is String and not a.is_empty() and (a.is_valid_float() or a.is_valid_int()))
	var bn: bool = b is int or b is float or (b is String and not b.is_empty() and (b.is_valid_float() or b.is_valid_int()))
	if an and bn:
		return -1 if _number(a) < _number(b) else (1 if _number(a) > _number(b) else 0)
	var ak := _collation_key(_string(a))
	var bk := _collation_key(_string(b))
	return -1 if ak < bk else (1 if ak > bk else 0)


func _collation_key(value: String) -> String:
	return value.to_lower().replace("é", "e").replace("É", "e")


func _elementwise(value: Variant, operation: String, decimals: Variant = 0) -> Variant:
	if value is Array:
		var result: Array = []
		for item in value: result.append(_elementwise(item, operation, decimals))
		return result
	var number := _number(value)
	match operation:
		"round":
			var factor := pow(10.0, _number(decimals))
			return floor(number * factor + 0.5) / factor
		"abs": return absf(number)
		"floor": return floor(number)
		"ceil": return ceil(number)
	return number


func _is_literal(node: Dictionary) -> bool:
	if node.k == "lit": return true
	if node.k == "array":
		for value in node.values:
			if not _is_literal(value): return false
		return true
	if node.k == "object":
		for value in node.values.values():
			if not _is_literal(value): return false
		return true
	return false


static func serialize_root(root: Dictionary, library_spec: Dictionary) -> String:
	var library_view := OpenUILibrary.new(library_spec)
	return "root = " + _serialize_value(root, library_view)


static func _serialize_value(value: Variant, library_view: OpenUILibrary) -> String:
	if value == null: return "null"
	if value is String: return JSON.stringify(value)
	if value is bool: return "true" if value else "false"
	if value is int or value is float: return str(value)
	if value is Array:
		var parts: Array[String] = []
		for item in value: parts.append(_serialize_value(item, library_view))
		return "[" + ", ".join(parts) + "]"
	if value is Dictionary and value.has("type") and value.has("props"):
		var args: Array[String] = []
		var params: Array = library_view.components.get(value.type, {}).get("params", [])
		var last := -1
		for i in params.size():
			if value.props.has(params[i].name): last = i
		for i in last + 1:
			args.append(_serialize_value(value.props.get(params[i].name), library_view))
		return str(value.type) + "(" + ", ".join(args) + ")"
	if value is Dictionary:
		var parts: Array[String] = []
		for key in value: parts.append(str(key) + ": " + _serialize_value(value[key], library_view))
		return "{" + ", ".join(parts) + "}"
	return "null"
