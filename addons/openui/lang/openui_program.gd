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

## MissingValue carries no data; one shared instance avoids an allocation per unresolved reference.
static var _missing := MissingValue.new()


var library: OpenUILibrary
var state: Dictionary = {}
# States referenced before their `$x = ...` line streamed in; their real default still applies once it arrives.
var _implicit_states: Dictionary = {}
var _statements: Dictionary = {}
var _statement_order: Array[String] = []
var _errors: Array[Dictionary] = []
var _unresolved: Dictionary = {} # ordered set of ids referenced but not defined
var _current_statement := ""
var _scope: Array[Dictionary] = []
var _state_default_mode := false
var _include_provenance := false
var runtime_values: Dictionary = {}
## Value functions whose result is not a pure function of their arguments; never cached.
const IMPURE_FUNCTIONS: Array[String] = ["Random", "Pick", "Shuffle", "Now", "Today"]
# Incremental evaluation. `_cache[id]` holds the value of a statement evaluated outside any Each scope together
# with the errors/unresolved names it produced. `_dependents[id]` lists the statements whose expression mentions
# `id` (defined or not) and `_state_dependents[name]` those that mention `$name`; the graph is built from the
# ASTs when a statement is installed. Changing a statement, a state or a Query result drops the cached values of
# everything that can reach it, so a streamed program only evaluates new/changed statements and their dependents.
var _info: Dictionary = {}
var _cache: Dictionary = {}
var _dependents: Dictionary = {}
var _state_dependents: Dictionary = {}
var _frames: Array[Dictionary] = []
var _state_seen: Dictionary = {}
var _runtime_seen: Dictionary = {}
var _incomplete := false
var _pending_id := ""
# The batch evaluator leaves the last `$state` statement as the current one when state defaults are done.
var _state_tag := ""
var _state_ids: Array[String] = []
var _fresh_states: Dictionary = {} # $names mentioned by statements installed since the last evaluation
var _runtime_ids: Dictionary = {} # Query/Mutation statements are always roots for orphan detection
var _pending_replaced: Dictionary = {}
var _pending_source := ""
## Statements evaluated from scratch by the last evaluation (diagnostics, tests, benchmarks).
var evaluated_count := 0


func _init(library_spec: Dictionary, functions: Dictionary = {}, include_provenance := false) -> void:
	library = OpenUILibrary.new(library_spec, functions)
	_include_provenance = include_provenance


func parse(text: String) -> Dictionary:
	var parsed := OpenUIParser.parse(text)
	clear_statements()
	for statement in parsed.statements: _put_statement(statement, false) # nothing is cached yet
	_state_tag = ""
	for statement in parsed.statements:
		if statement.kind == "state": _state_tag = statement.id
	_incomplete = parsed.incomplete
	return _evaluate(parsed.statements)


## Re-evaluates the statements installed by the last parse()/update_stream() against the current `state` and
## `runtime_values`; only statements that depend on something that changed are evaluated again.
func reevaluate() -> Dictionary:
	return _evaluate([])


## The installed statement `{id, kind, expr}` for `id` ({} when it has not been defined yet). While
## streaming this includes the auto-closed pending statement.
func statement(id: String) -> Dictionary:
	return _statements.get(id, {})


## Drops every statement and cached value. `state` and `runtime_values` are kept.
func clear_statements() -> void:
	_statements.clear()
	_statement_order.clear()
	_info.clear()
	_cache.clear()
	_dependents.clear()
	_state_dependents.clear()
	_pending_id = ""
	_pending_replaced = {}
	_pending_source = ""
	_state_ids.clear()
	_runtime_ids.clear()
	_state_tag = ""


## Streaming entry point: `committed` are newly completed statements (ASTs the caller parsed once, never
## re-parsed), `pending` is the auto-closed unfinished statement ({} for none). Equivalent to parse() of the
## same statements joined by newlines, but only new or changed statements are evaluated.
func update_stream(committed: Array, pending: Dictionary, pending_source: String, incomplete: bool) -> Dictionary:
	_revert_pending()
	for statement in committed: _put_statement(statement)
	_state_tag = _state_ids.back() if not _state_ids.is_empty() else ""
	var fresh: Array = committed.duplicate()
	if not pending.is_empty():
		_pending_id = pending.id
		_pending_replaced = _statements.get(pending.id, {})
		_pending_source = pending_source
		_put_statement(pending)
		fresh.append(pending)
	_incomplete = incomplete
	return _evaluate(fresh)


func _revert_pending() -> void:
	if _pending_id.is_empty(): return
	var id := _pending_id
	_pending_id = ""
	_pending_source = ""
	if _pending_replaced.is_empty():
		_unregister(id)
		_statements.erase(id)
		_info.erase(id)
		_runtime_ids.erase(id)
		if not _statement_order.is_empty() and _statement_order.back() == id: _statement_order.pop_back()
		else: _statement_order.erase(id)
		_invalidate(id)
	else:
		_put_statement(_pending_replaced)
	_pending_replaced = {}


func _put_statement(statement: Dictionary, invalidate := true) -> void:
	var id: String = statement.id
	if _statements.has(id): _unregister(id)
	else:
		_statement_order.append(id)
		if statement.kind == "state": _state_ids.append(id)
	_statements[id] = statement
	if statement.kind == "query" or statement.kind == "mutation": _runtime_ids[id] = true
	else: _runtime_ids.erase(id)
	var refs := {}
	var states := {}
	OpenUIParser.collect_refs(statement.expr, refs, states)
	_info[id] = {"refs": refs, "states": states}
	for ref in refs:
		if not _dependents.has(ref): _dependents[ref] = {}
		_dependents[ref][id] = true
	for name in states:
		if not _state_dependents.has(name): _state_dependents[name] = {}
		_state_dependents[name][id] = true
	_fresh_states.merge(states)
	if invalidate: _invalidate(id)


func _unregister(id: String) -> void:
	var info: Dictionary = _info.get(id, {})
	for ref in info.get("refs", {}):
		if _dependents.has(ref): _dependents[ref].erase(id)
	for name in info.get("states", {}):
		if _state_dependents.has(name): _state_dependents[name].erase(id)


func _invalidate(id: String, visited: Dictionary = {}) -> void:
	if visited.has(id): return
	visited[id] = true
	_cache.erase(id)
	var consumers: Variant = _dependents.get(id)
	if consumers == null: return
	for consumer in consumers: _invalidate(consumer, visited)


func _invalidate_state(name: String) -> void:
	var consumers: Variant = _state_dependents.get(name)
	if consumers == null: return
	var visited := {}
	for consumer in consumers: _invalidate(consumer, visited)


func _sync_external_inputs() -> void:
	for name in state:
		var value: Variant = state[name]
		if not _state_seen.has(name) or typeof(_state_seen[name]) != typeof(value) or _state_seen[name] != value:
			_invalidate_state(name)
			_state_seen[name] = value.duplicate(true) if value is Array or value is Dictionary else value
	if runtime_values != _runtime_seen:
		for id in runtime_values:
			if not _runtime_seen.has(id) or _runtime_seen[id] != runtime_values[id]: _invalidate(id)
		for id in _runtime_seen:
			if not runtime_values.has(id): _invalidate(id)
		_runtime_seen = runtime_values.duplicate(true)


func _evaluate(fresh: Array) -> Dictionary:
	_errors.clear()
	_unresolved.clear()
	_frames.clear()
	evaluated_count = 0
	_initialize_state(fresh)
	_current_statement = _state_tag
	_sync_external_inputs()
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
		if error.has("severity"):
			summary.severity = error.severity
		summaries.append(summary)
	return {
		"root": root,
		"errors": summaries,
		"errorObjects": _errors.duplicate(true),
		"unresolved": _unresolved_list(),
		"orphans": orphans,
		"incomplete": _incomplete,
		"state": state.duplicate(true),
		"statements": _statement_order.duplicate(),
	}


func merge(existing: String, patch: String) -> Dictionary:
	return OpenUIParser.merge(existing, patch)


func _initialize_state(statements: Array) -> void:
	var all_states := _fresh_states
	_fresh_states = {}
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
		return _missing
	if visiting.has(id):
		_unresolve(id)
		_taint()
		return _missing
	var statement: Dictionary = _statements[id]
	if statement.kind == "query":
		if runtime_values.has(id): return runtime_values[id]
		return _query_default(statement.expr, visiting)
	if statement.kind == "mutation":
		if runtime_values.has(id): return runtime_values[id]
		return {"status": "idle", "data": null, "error": null}
	var cacheable := _scope.is_empty() and not _state_default_mode
	if cacheable:
		var entry: Variant = _cache.get(id)
		if entry != null:
			for error in entry.errors: _errors.append(error)
			_unresolved.merge(entry.unresolved)
			if not _frames.is_empty(): _frames.back().unresolved.merge(entry.unresolved)
			return entry.value
		_frames.append({"errors": _errors.size(), "unresolved": {}, "taint": false})
		evaluated_count += 1
	var previous := _current_statement
	_current_statement = id
	var next := visiting.duplicate()
	next.append(id)
	var value := _eval(statement.expr, false, next)
	_current_statement = previous
	if cacheable: _store(id, value)
	return value


func _store(id: String, value: Variant) -> void:
	var frame: Dictionary = _frames.pop_back()
	if not _frames.is_empty():
		var parent: Dictionary = _frames.back()
		if frame.taint: parent.taint = true
		parent.unresolved.merge(frame.unresolved)
	if frame.taint: return
	_cache[id] = {"value": value, "errors": _errors.slice(frame.errors), "unresolved": frame.unresolved}


func _taint() -> void:
	if not _frames.is_empty(): _frames.back().taint = true


func _eval(node: Dictionary, value_position: bool = false, visiting: Array[String] = []) -> Variant:
	match node.k:
		"lit": return node.v
		"state":
			return state.get(node.n)
		"ref":
			for scope in _scope:
				if scope.has(node.n): return scope[node.n]
			return _resolve_statement(node.n, visiting)
		"array":
			var array: Array = []
			# Long arrays of statement references (a streamed list) take the cache directly.
			var direct := _scope.is_empty() and not _state_default_mode
			for child in node.values:
				if direct and child.k == "ref":
					var entry: Variant = _cache.get(child.n)
					if entry != null:
						if not entry.errors.is_empty() or not entry.unresolved.is_empty():
							for error in entry.errors: _errors.append(error)
							_unresolved.merge(entry.unresolved)
							if not _frames.is_empty(): _frames.back().unresolved.merge(entry.unresolved)
						if not entry.value is MissingValue: array.append(entry.value)
						continue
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
		return _missing if value_position else null
	if OpenUIParser.BUILTINS.has(name):
		return _builtin(name, node.args, visiting)
	if name == "Action" or _is_action(name):
		if _state_default_mode: return null
		return _action(name, node.args, visiting)
	if node.at:
		if library.functions.has(name):
			if _state_default_mode: return null
			if IMPURE_FUNCTIONS.has(name): _taint()
			return _custom_function(name, node, visiting)
		_add_error("unknown-function", "parser", name)
		return null
	return _component(node, visiting)


func _component(node: Dictionary, visiting: Array[String]) -> Variant:
	var name: String = node.name
	if not library.components.has(name):
		_add_error("unknown-component", "parser", name)
		return _missing
	var definition: Dictionary = library.components[name]
	var params: Array = definition.params
	var props := {}
	if node.args.size() > params.size():
		var extra_start := _errors.size()
		_add_error("excess-args", "parser", name)
		_mark_errors_warning(extra_start)
	for i in mini(node.args.size(), params.size()):
		var param: Dictionary = params[i]
		var argument: Dictionary = node.args[i]
		if argument.k == "lit" and argument.v == null:
			if param.has_default:
				props[param.name] = param.default
			elif param.required:
				_add_error("null-required", "parser", name, "/" + param.name, "", true)
				return _missing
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
			if param.has_default:
				props[param.name] = param.default
			elif param.required:
				_add_error("null-required", "parser", name, "/" + param.name, "", true)
				return _missing
			continue
		var validation_start := _errors.size()
		var checked := _validate_schema(value, param.schema, name, "/" + param.name, argument)
		if _errors.size() > validation_start:
			_mark_errors_warning(validation_start)
		if not checked.valid:
			if param.has_default: props[param.name] = param.default
			elif param.required: return _missing
			continue
		if checked.value != null:
			props[param.name] = checked.value
	for param in params:
		if param.required and not props.has(param.name):
			if param.has_default:
				props[param.name] = param.default
			else:
				_add_error("missing-required", "parser", name, "/" + param.name, "", true)
				return _missing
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
		var refresh: Variant = 0.0
		if kind == "query" and args.size() > 3:
			var raw_refresh: Variant = _eval(args[3])
			if raw_refresh is int or raw_refresh is float: refresh = raw_refresh
		calls.append({
			"statementId": id,
			"tool": str(_eval(args[0])) if not args.is_empty() else "",
			"args": _eval(args[1]) if args.size() > 1 else {},
			"refresh": refresh,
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
		var slot := library.is_component_slot(item_schema)
		var required_type := library.ref_name(item_schema) if slot else ""
		var any_type := required_type.is_empty() or item_schema.has("anyOf")
		for item in value:
			if item == null:
				output.append(null)
			elif slot:
				if item is Dictionary and item.has("type"):
					if any_type or item.type == required_type: output.append(item)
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
	if node.args.size() > params.size():
		var extra_start := _errors.size()
		_add_error("excess-args", "parser", name)
		_mark_errors_warning(extra_start)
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
			if param.has_default:
				arguments[param.name] = param.default
			elif ast.k == "lit" and param.required:
				_add_error("null-required", "parser", name, "/" + param.name)
				invalid = true
			elif param.required:
				return null
			continue
		var before := _errors.size()
		var checked := _validate_schema(value, param.schema, name, "/" + param.name, ast)
		if not checked.valid:
			if param.has_default:
				arguments[param.name] = param.default
			elif param.required:
				invalid = true
			if not _is_literal(ast) and _errors.size() > before:
				_errors[_errors.size() - 1].code = "runtime-error"
			elif _errors.size() > before and (not param.required or param.has_default):
				_mark_errors_warning(before)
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
	for id in _runtime_ids:
		if not reachable.has(id): reachable[id] = true; queue.append(id)
	while not queue.is_empty():
		var current := queue.pop_back()
		var refs: Dictionary = _info[current].refs
		for ref in refs:
			if not reachable.has(ref) and _statements.has(ref): reachable[ref] = true; queue.append(ref)
	var result: Array[String] = []
	if reachable.size() >= _statements.size(): return result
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


func _mark_errors_warning(start: int) -> void:
	for index in range(start, _errors.size()):
		_errors[index].severity = "warning"


func _unresolve(name: String) -> void:
	_unresolved[name] = true
	if not _frames.is_empty(): _frames.back().unresolved[name] = true


func _unresolved_list() -> Array[String]:
	var list: Array[String] = []
	list.assign(_unresolved.keys())
	return list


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
