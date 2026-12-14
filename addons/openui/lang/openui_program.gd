class_name OpenUIProgram
extends RefCounted

## Public OpenUI Lang API:
## - `OpenUIProgram.new(library_spec, functions)` loads a LibrarySpec JSON.
## - `parse(text)` parses and evaluates a complete program.
## - `merge(existing, patch)` applies the section 7 incremental-edit rules.
## - `serialize_root(root)` serializes an evaluated component tree.
## Use OpenUIStreamParser for `push(chunk)`, `end()`, and `result()`.
##
## The pipeline is @openuidev/lang-core 1.3.0's (parser.ts buildResult, then evaluate-tree.ts):
## statements are materialized against the library schema (OpenUIMaterializer: references inlined, literal
## props validated, components missing a required prop dropped, everything dynamic kept as AST), then the
## root element is evaluated against `state` and Query/Mutation results (OpenUIEvaluator). Results are
## identical to lang-core's at every streamed prefix (tools/stream_equality/run.mjs checks this).
##
## Result: {root, errors, errorObjects, unresolved, orphans, incomplete, state, statements}. `state` is
## lang-core's stateDeclarations: each `$name`'s declared default, null for a `$name` used but not
## declared. The live values are in `program.state`, which keeps what the user changed.

var library: OpenUILibrary
## The runtime store: $name -> value. Declared defaults fill it; values the host or user set are kept.
var state: Dictionary = {}
## Query and Mutation results the host fetched: statement id -> value.
var runtime_values: Dictionary = {}
## Statements materialized from scratch by the last build (diagnostics, tests, benchmarks).
var evaluated_count := 0

var _include_provenance := false
var _statements: Dictionary = {}
var _statement_order: Array[String] = []
# State values this program wrote as defaults and nobody has changed since: they follow new defaults.
var _pristine: Dictionary = {}
# The last build, kept for reevaluate(): materialized root, declarations, queries, mutations, parse errors.
var _built: Dictionary = {}
# Pure lowerings kept across builds (see OpenUIMaterializer), one cache per value of the `partial` flag,
# and who references whom among them.
var _caches := {false: {}, true: {}}
var _dependents: Dictionary = {}
# Statement id -> [statement, the $names its expression mentions].
var _state_names: Dictionary = {}


func _init(library_spec: Dictionary, functions: Dictionary = {}, include_provenance := false) -> void:
	library = OpenUILibrary.new(library_spec, functions)
	_include_provenance = include_provenance


func parse(text: String) -> Dictionary:
	var clean := OpenUILexer.preprocess(text)
	if clean.is_empty(): return empty_result(true)
	var closed := OpenUILexer.auto_close(clean)
	var statements := OpenUIParser.parse_statements(closed.text)
	if statements.is_empty(): return empty_result(closed.incomplete)
	return build(statements, closed.incomplete)


## Re-evaluates the statements installed by the last parse()/build() against the current `state` and
## `runtime_values`.
func reevaluate() -> Dictionary:
	if _built.is_empty(): return empty_result(true)
	return _evaluate()


## The installed statement `{id, kind, expr}` for `id` ({} when it has not been defined yet). While
## streaming this includes the auto-closed pending statement.
func statement(id: String) -> Dictionary:
	return _statements.get(id, {})


## Drops every statement. `state` and `runtime_values` are kept.
func clear_statements() -> void:
	_statements.clear()
	_statement_order.clear()
	_built = {}
	_caches = {false: {}, true: {}}
	_dependents.clear()
	_state_names.clear()


## lang-core's emptyResult: nothing to render yet, no errors.
func empty_result(incomplete: bool) -> Dictionary:
	clear_statements()
	_apply_state({})
	return {"root": null, "errors": [], "errorObjects": [], "unresolved": [], "orphans": [], "incomplete": incomplete, "state": {}, "statements": []}


## Builds the result of a statement list (parse order; a later statement with the same id replaces the
## earlier one in its place). `partial_ref` ({name, ids}) is a `$name` still being typed at the end of a
## stream: the statements in `ids` do not declare it as an implicit null state yet.
func build(statements: Array, incomplete: bool, partial_ref: Dictionary = {}) -> Dictionary:
	var previous := _statements
	_statements = {}
	_statement_order.clear()
	for item in statements:
		if not _statements.has(item.id): _statement_order.append(item.id)
		_statements[item.id] = item
	for id in previous:
		if not is_same(previous[id], _statements.get(id)): _invalidate(id)
	for id in _statements:
		if not previous.has(id): _invalidate(id)
	var syms := {}
	for id in _statement_order: syms[id] = _statements[id].expr
	var entry := _pick_entry()
	var materializer := OpenUIMaterializer.new(library, syms, incomplete, _caches[incomplete], _dependents)
	for id in _statement_order:
		if id != entry and _statements[id].kind == "value": materializer.unreached[id] = true
	materializer.check.statement_id = entry
	var root_element: Variant = null
	var root_expression: Variant = null
	if not entry.is_empty():
		var value: Variant = materializer.entry_value(entry)
		if OpenUISchemaCheck.is_element(value): root_element = OpenUIMaterializer.with_statement_id(value, entry)
		elif OpenUISchemaCheck.is_ast(value) and _contains_component(value): root_expression = value
	var declarations := {}
	var queries := {}
	var mutations := {}
	for id in _statement_order:
		var item: Dictionary = _statements[id]
		match item.kind:
			"state": declarations[id] = _state_default(materializer.value(item.expr), declarations)
			"query", "mutation":
				var args: Array = materializer.within(id, func() -> Array:
					var lowered: Array = []
					for arg in item.expr.args: lowered.append(materializer.expr(arg))
					return lowered)
				var record := {"tool": args[0] if args.size() > 0 else null, "args": args[1] if args.size() > 1 else null}
				if item.kind == "query":
					record.defaults = args[2] if args.size() > 2 else null
					record.refresh = args[3] if args.size() > 3 else null
					record.reads = _query_reads([record.tool, record.args])
					queries[id] = record
				else:
					mutations[id] = record
	for cycle in _query_cycles(queries):
		materializer.check.statement_id = cycle[0]
		materializer.check.issue("Query", "", "query-cycle", ", ".join(cycle))
	for id in _statement_order:
		for name in _mentioned_states(id):
			if name == partial_ref.get("name") and partial_ref.get("ids", {}).has(id): continue
			if not declarations.has(name): declarations[name] = null
	materializer.check.statement_id = entry
	var root_name := library.root_name
	if entry.is_empty():
		materializer.check.issue(root_name, "", "no-root", "No root statement, and no statement calls the root component " + root_name if not root_name.is_empty() else "No root statement")
	elif root_element == null and root_expression == null and not _resolves_to_component_call(syms[entry], syms):
		materializer.check.issue(root_name, "", "no-root", "root does not evaluate to a component")
	elif entry != "root":
		materializer.check.issue(root_name, "", "no-root", "No root statement. Rendering the first statement that calls the root component " + root_name)
		if root_element != null: materializer.check.errors.back().severity = "warning"
	var orphans: Array[String] = []
	if not entry.is_empty(): orphans.assign(materializer.unreached.keys())
	var unresolved: Array[String] = []
	var seen := {}
	for name in materializer.unres:
		if not seen.has(name):
			seen[name] = true
			unresolved.append(name)
	evaluated_count = materializer.computed
	_built = {"root_element": root_element, "root_expression": root_expression, "declarations": declarations, "queries": queries, "mutations": mutations, "errors": materializer.check.errors, "unresolved": unresolved, "orphans": orphans, "incomplete": incomplete}
	return _evaluate()


func _evaluate() -> Dictionary:
	_apply_state(_built.declarations)
	var evaluator := _evaluator()
	var root: Variant = null
	if _built.root_element != null:
		root = evaluator.summarize(evaluator.element(_built.root_element))
	elif _built.root_expression != null:
		var value: Variant = evaluator.evaluate(_built.root_expression)
		if OpenUISchemaCheck.is_element(value): root = evaluator.summarize(evaluator.element(value))
		else: evaluator.errors.append({"source": "runtime", "code": "no-root", "statementId": "root", "message": "root does not evaluate to a component"})
	var error_objects: Array = _built.errors.duplicate(true)
	error_objects.append_array(evaluator.errors)
	var summaries: Array[Dictionary] = []
	for error in error_objects:
		var summary := {"code": error.code}
		if error.has("statementId"): summary.statementId = error.statementId
		if error.has("severity"): summary.severity = error.severity
		summaries.append(summary)
	return {
		"root": root,
		"errors": summaries,
		"errorObjects": error_objects,
		"unresolved": _built.unresolved.duplicate(),
		"orphans": _built.orphans.duplicate(),
		"incomplete": _built.incomplete,
		"state": _json_value(_built.declarations),
		"statements": _statement_order.duplicate(),
	}


func _evaluator() -> OpenUIEvaluator:
	var evaluator := OpenUIEvaluator.new(library)
	evaluator.state = state
	evaluator.runtime_values = runtime_values
	evaluator.provenance = _include_provenance
	for id in _built.get("queries", {}): evaluator.queries[id] = _built.queries[id].defaults
	for id in _built.get("mutations", {}): evaluator.mutations[id] = true
	return evaluator


## lang-core's store.initialize: new `$names` take their default; values still at the default this program
## wrote follow a new default; values someone changed stay. Defaults no longer declared are dropped.
func _apply_state(declarations: Dictionary) -> void:
	for name in _pristine.keys():
		if declarations.has(name): continue
		if state.has(name) and _same(state[name], _pristine[name]): state.erase(name)
		_pristine.erase(name)
	for name in declarations:
		var value: Variant = null if _is_undefined(declarations[name]) else _json_value(declarations[name])
		if not state.has(name) or (_pristine.has(name) and _same(state[name], _pristine[name])):
			if not state.has(name) or not _same(state[name], value):
				state[name] = value.duplicate(true) if value is Array or value is Dictionary else value
			_pristine[name] = value
		else:
			_pristine.erase(name)


## A copy as JSON would carry it: JavaScript's undefined (OpenUISchemaCheck.UNDEFINED) is left out of
## objects and becomes null in arrays.
static func _json_value(value: Variant) -> Variant:
	if value is Array:
		var items: Array = []
		for item in value: items.append(null if _is_undefined(item) else _json_value(item))
		return items
	if value is Dictionary:
		var object := {}
		for key in value:
			if not _is_undefined(value[key]): object[key] = _json_value(value[key])
		return object
	return value


static func _is_undefined(value: Variant) -> bool:
	return value is Object and is_same(value, OpenUISchemaCheck.UNDEFINED)


## Drop the cached lowerings of a statement that changed, and of everything that references it.
func _invalidate(id: String) -> void:
	_state_names.erase(id)
	for cache in _caches.values():
		cache.erase("v:" + id)
		cache.erase("e:" + id)
		cache.erase("r:" + id)
	var consumers: Variant = _dependents.get(id)
	if consumers == null: return
	_dependents.erase(id)
	for consumer in consumers: _invalidate(consumer)


## The $names a statement's expression mentions (Query/Mutation arguments included).
func _mentioned_states(id: String) -> Array:
	var item: Dictionary = _statements[id]
	var known: Variant = _state_names.get(id)
	if known != null and is_same(known[0], item): return known[1]
	var nodes: Array = item.expr.args if item.kind == "query" or item.kind == "mutation" else [item.expr]
	var names := {}
	for node in nodes:
		for name in _state_refs(node): names[name] = true
	_state_names[id] = [item, names.keys()]
	return names.keys()


static func _same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b


func merge(existing: String, patch: String) -> Dictionary:
	return OpenUIParser.merge(existing, patch)


## Query or Mutation calls for the host to run: {statementId, tool, args, refresh}.
func runtime_calls(kind: String) -> Array[Dictionary]:
	var calls: Array[Dictionary] = []
	var records: Dictionary = _built.get("queries" if kind == "query" else "mutations", {})
	var evaluator := _evaluator()
	for id in records:
		var record: Dictionary = records[id]
		var refresh: Variant = 0.0
		if kind == "query" and record.refresh != null:
			var raw_refresh: Variant = evaluator.evaluate(record.refresh)
			if raw_refresh is int or raw_refresh is float: refresh = raw_refresh
		var args: Variant = evaluator.evaluate(record.args) if record.args != null else {}
		calls.append({
			"statementId": id,
			"tool": str(evaluator.evaluate(record.tool)) if record.tool != null else "",
			"args": args if args != null else {},
			"refresh": refresh,
		})
	return calls


# ─── lang-core buildResult helpers ───

## `root`, else the first value statement that calls the library's root component.
func _pick_entry() -> String:
	if _statements.has("root"): return "root"
	for id in _statement_order:
		var item: Dictionary = _statements[id]
		if item.kind == "value" and OpenUIMaterializer.is_component_call(item.expr) and item.expr.name == library.root_name: return id
	return ""


static func _resolves_to_component_call(node: Variant, syms: Dictionary) -> bool:
	var seen := {}
	while node is Dictionary and node.get("k") == "ref" and not seen.has(node.n):
		seen[node.n] = true
		node = syms.get(node.n)
	return OpenUIMaterializer.is_component_call(node)


static func _contains_component(node: Dictionary) -> bool:
	var found := [false]
	OpenUIMaterializer.walk(node, func(current: Dictionary) -> void:
		if OpenUIMaterializer.is_component_call(current): found[0] = true)
	return found[0]


static func _state_refs(node: Variant) -> Array:
	var names := {}
	OpenUIMaterializer.walk(node, func(current: Dictionary) -> void:
		if current.k == "state": names[current.n] = true)
	return names.keys()


static func _query_reads(nodes: Array) -> Array:
	var reads := {}
	for node in nodes:
		OpenUIMaterializer.walk(node, func(current: Dictionary) -> void:
			if current.k == "rt" and current.refType == "query": reads[current.n] = true)
	return reads.keys()


## Queries that read each other's results (a loop, or a query reading itself), members in statement order.
static func _query_cycles(queries: Dictionary) -> Array:
	var order := {}
	for id in queries: order[id] = order.size()
	var done := {}
	var path: Array = []
	var cycles: Array = []
	var visit := func(id: String, visit: Callable) -> void:
		path.append(id)
		for dependency in queries[id].reads:
			var at := path.find(dependency)
			if at >= 0:
				var cycle: Array = path.slice(at)
				cycle.sort_custom(func(a: String, b: String) -> bool: return order[a] < order[b])
				cycles.append(cycle)
			elif queries.has(dependency) and not done.has(dependency):
				visit.call(dependency, visit)
		path.pop_back()
		done[id] = true
	for id in queries:
		if not done.has(id): visit.call(id, visit)
	return cycles


## lang-core's stateDefault: a default is evaluated once, with the defaults declared above it; only
## built-in functions run (library functions and actions exist only in the client, so they give null).
func _state_default(value: Variant, declared: Dictionary) -> Variant:
	if OpenUISchemaCheck.is_ast(value):
		var builtins_only := [true]
		OpenUIMaterializer.walk(value, func(current: Dictionary) -> void:
			if current.k == "call" and not OpenUIParser.BUILTINS.has(current.name): builtins_only[0] = false)
		if not builtins_only[0]: return null
		var evaluator := OpenUIEvaluator.new(library)
		evaluator.state = declared
		evaluator.host_calls = false
		evaluator.keep_undefined = true
		return evaluator.evaluate(value)
	if value is Array:
		var items: Array = []
		for item in value: items.append(_state_default(item, declared))
		return items
	if value is Dictionary and not OpenUISchemaCheck.is_element(value):
		var object := {}
		for key in value: object[key] = _state_default(value[key], declared)
		return object
	return value


# ─── Serialization ───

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
