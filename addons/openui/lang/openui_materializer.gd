class_name OpenUIMaterializer
extends RefCounted

## Parse-time lowering of statement ASTs, a port of @openuidev/lang-core 1.3.0's materialize.ts.
##
## `value()` turns an expression into what a component prop holds: plain values for literals, element nodes
## for components (their literal props validated against the library schema, a component missing a required
## prop dropped), and AST for anything only the runtime can compute ($state, operators, function calls,
## actions). Those runtime expressions go through `expr()`, which inlines references to other statements,
## names props of components called inside them and validates only literal arguments of library calls.
##
## Element nodes are dictionaries: {__el, typeName, props, dynamic, statementId, sid}. `dynamic` is
## lang-core's hasDynamicProps (some prop still holds AST); `statementId` names the statement a referenced
## element came from; `sid` is the statement whose text wrote the component (provenance for renderers).
## Runtime AST adds two kinds to the parser's: {k: "ph", n} for a reference to nothing and
## {k: "rt", n, refType} for a reference to a Query or Mutation statement; calls gain `mapped` (args by
## param name) and `sid`.
##
## One materializer serves one build: references are memoized per pass (a statement referenced twice is
## lowered and reports its errors once) unless the result met an unresolved or cyclic reference.
##
## Across builds (streaming), `cache` keeps each pure lowering: one that met no unresolved or cyclic
## reference, so its value cannot depend on where it was reached from. Its trace (its own errors, and the
## references it resolved, in order) is replayed instead of lowering the statement again, so errors, memo
## hits and reached statements come out exactly as a fresh lowering's. The owner drops the entries of
## changed statements and of everything that references them (`dependents`).

const _LIT_NULL := {"k": "lit", "v": null}

var library: OpenUILibrary
var check := OpenUISchemaCheck.new()
## Statement id -> expression (a state statement's initializer).
var syms: Dictionary = {}
## Names referenced but not defined, or referenced from inside their own definition, in order met.
var unres: Array = []
## Value statements nothing has referenced yet.
var unreached: Dictionary = {}
## Pure lowerings from earlier builds: "v:id" (value), "e:id" (runtime expression), "r:id" (the entry)
## -> {value, trace, refs, partial}. A lowering whose checks depended on `partial` (an enum, required object
## keys, also in what it references) is kept under the key plus "|partial" or "|complete".
var cache: Dictionary = {}
## Statement id -> ids whose cached lowering resolved it.
var dependents: Dictionary = {}
## Statements lowered from scratch in this build (cache misses).
var computed := 0
var _visited: Dictionary = {}
var _memo: Dictionary = {}
var _memo_sensitive: Dictionary = {}
# Recording frames of the lowerings in progress: {trace, refs, mark}; `mark` is where the frame's own
# errors start in check.errors.
var _frames: Array[Dictionary] = []


func _init(compiled: OpenUILibrary, statements: Dictionary, partial: bool, shared_cache: Dictionary = {}, shared_dependents: Dictionary = {}) -> void:
	library = compiled
	syms = statements
	cache = shared_cache
	dependents = shared_dependents
	check.partial = partial
	check.components = compiled.components
	check.warnings = true


## The entry statement's value, lowered directly (not as a reference: it is not memoized and does not
## guard against cycles through itself, as in lang-core).
func entry_value(id: String) -> Variant:
	var key := "r:" + id
	var cached: Variant = _cached(key)
	if cached != null:
		_replay(cached)
		return cached.value
	return _lower(key, id, func() -> Variant: return value(syms[id]))


func _cached(key: String) -> Variant:
	var entry: Variant = cache.get(key)
	if entry == null: entry = cache.get(key + ("|partial" if check.partial else "|complete"))
	return entry


## Lower a statement inside a recording frame; a pure result is cached.
func _lower(key: String, id: String, lowering: Callable) -> Variant:
	var unresolved_before := unres.size()
	var reads_before := check.partial_reads
	_frames.append({"trace": [], "refs": {}, "mark": check.errors.size()})
	var result: Variant = lowering.call()
	var frame: Dictionary = _frames.pop_back()
	_flush(frame)
	computed += 1
	if unres.size() == unresolved_before:
		var sensitive := check.partial_reads != reads_before
		var stored := key + ("|partial" if check.partial else "|complete") if sensitive else key
		cache[stored] = {"value": result, "trace": frame.trace, "refs": frame.refs, "sensitive": sensitive}
		for ref in frame.refs:
			if not dependents.has(ref): dependents[ref] = {}
			dependents[ref][id] = true
	return result


## Move the errors reported since the frame's mark into its trace.
func _flush(frame: Dictionary) -> void:
	var errors: Array = check.errors
	for i in range(frame.mark, errors.size()): frame.trace.append(errors[i])
	frame.mark = errors.size()


## Report a cached lowering's errors and resolve its references again, in their original order.
func _replay(entry: Dictionary) -> void:
	if entry.sensitive: check.partial_reads += 1 # its enclosing lowerings depend on `partial` too
	_frames.append({}) # nested references are not recorded: they are in the cached trace already
	for event in entry.trace:
		if event is Dictionary: check.errors.append(event)
		else: _resolve(event[1], event[0])
	_frames.pop_back()


## A copy of `element` tagged with the statement it came from (lang-core's withStatementId).
static func with_statement_id(element: Dictionary, id: String) -> Dictionary:
	if element.statementId.is_empty() or element.statementId == id:
		element.statementId = id
		return element
	var copy := element.duplicate()
	copy.statementId = id
	copy.erase("_summary") # a renderer summary names the statement
	return copy


## True for a call to a library component (not `@`, a built-in, Query or Mutation).
static func is_component_call(node: Variant) -> bool:
	return node is Dictionary and node.get("k") == "call" and not is_fn(node) and not OpenUIParser.is_builtin(node.name) and not OpenUIParser.RESERVED.has(node.name)


## True for `@Name(...)` where Name is not a built-in: lang-core's `fn` flag.
static func is_fn(node: Dictionary) -> bool:
	return node.get("at", false) and not OpenUIParser.is_builtin(node.name)


## Calls every node of an AST, mapped component props included.
static func walk(node: Variant, visit: Callable) -> void:
	if not node is Dictionary: return
	visit.call(node)
	match node.get("k"):
		"call":
			for arg in node.args: walk(arg, visit)
			for key in node.get("mapped", {}): walk(node.mapped[key], visit)
		"array":
			for value in node.values: walk(value, visit)
		"object":
			for key in node.values: walk(node.values[key], visit)
		"binary": walk(node.left, visit); walk(node.right, visit)
		"unary": walk(node.value, visit)
		"ternary": walk(node.condition, visit); walk(node.yes, visit); walk(node.no, visit)
		"member": walk(node.object, visit)
		"index": walk(node.object, visit); walk(node.index, visit)
		"assign": walk(node.value, visit)


## Run `callable` with errors reported against statement `id`.
func within(id: String, callable: Callable) -> Variant:
	var previous := check.statement_id
	check.statement_id = id
	var result: Variant = callable.call()
	check.statement_id = previous
	return result


func value(node: Dictionary) -> Variant:
	match node.k:
		"ref": return _resolve(node.n, false)
		"lit": return node.v
		"ph": return null
		"array":
			var items: Array = []
			for item in node.values:
				if item.k == "ph": continue
				var lowered: Variant = value(item)
				if lowered == null and (item.k == "call" or item.k == "ref"): continue
				items.append(lowered)
			return items
		"object":
			var object := {}
			for key in node.values: object[key] = value(node.values[key])
			return object
		"call": return _call_value(node)
		"state", "rt", "binary", "unary", "ternary", "member", "index", "assign": return expr(node)
	return node


func expr(node: Dictionary, scoped: Dictionary = {}) -> Dictionary:
	match node.k:
		"ref": return node if scoped.has(node.n) else _resolve(node.n, true)
		"call":
			if is_fn(node) and not _is_runtime_call(node.name):
				check.issue(node.name, "", "unknown-function")
				return _LIT_NULL
			var lazy := _lazy_builtin(node, scoped)
			if not lazy.is_empty(): return lazy
			if _is_runtime_call(node.name): return _runtime_call(node, scoped)
			var args: Array = []
			for arg in node.args: args.append(expr(arg, scoped))
			var lowered := {"k": "call", "name": node.name, "args": args, "at": node.get("at", false), "sid": check.statement_id}
			if library.components.has(node.name):
				var params: Array = library.components[node.name].params
				var mapped := {}
				for i in mini(params.size(), args.size()): mapped[params[i].name] = args[i]
				lowered.mapped = mapped
			else:
				check.issue(node.name, "", "unknown-component")
			return lowered
		"array":
			var values: Array = []
			for item in node.values: values.append(expr(item, scoped))
			return {"k": "array", "values": values}
		"object":
			var values := {}
			for key in node.values: values[key] = expr(node.values[key], scoped)
			return {"k": "object", "values": values}
		"binary": return {"k": "binary", "op": node.op, "left": expr(node.left, scoped), "right": expr(node.right, scoped)}
		"unary": return {"k": "unary", "op": node.op, "value": expr(node.value, scoped)}
		"ternary": return {"k": "ternary", "condition": expr(node.condition, scoped), "yes": expr(node.yes, scoped), "no": expr(node.no, scoped)}
		"member": return {"k": "member", "object": expr(node.object, scoped), "field": node.field}
		"index": return {"k": "index", "object": expr(node.object, scoped), "index": expr(node.index, scoped)}
		"assign": return {"k": "assign", "target": node.target, "value": expr(node.value, scoped)}
	return node


## lang-core's resolveRef: inline a statement, memoized per pass, cycles and unknown names unresolved.
func _resolve(name: String, expr_mode: bool) -> Variant:
	if _visited.has(name) or not syms.has(name):
		unres.append(name)
		return {"k": "ph", "n": name} if expr_mode else null
	var parent: Variant = _frames.back() if not _frames.is_empty() and not _frames.back().is_empty() else null
	if parent != null:
		_flush(parent)
		parent.trace.append([expr_mode, name])
		parent.refs[name] = true
	var result: Variant = _resolve_defined(name, expr_mode)
	if parent != null: parent.mark = check.errors.size()
	return result


func _resolve_defined(name: String, expr_mode: bool) -> Variant:
	var target: Dictionary = syms[name]
	unreached.erase(name)
	if target.k == "call" and OpenUIParser.RESERVED.has(target.name):
		return {"k": "rt", "n": name, "refType": "mutation" if target.name == "Mutation" else "query"}
	var key := ("e:" if expr_mode else "v:") + name
	if _memo.has(key):
		if _memo_sensitive.has(key): check.partial_reads += 1
		return _memo[key]
	var cached: Variant = _cached(key)
	if cached != null:
		if cached.sensitive: _memo_sensitive[key] = true
		_replay(cached)
		_memo[key] = cached.value
		return cached.value
	_visited[name] = true
	var previous := check.statement_id
	check.statement_id = name
	var unresolved_before := unres.size()
	var reads_before := check.partial_reads
	var result: Variant = _lower(key, name, func() -> Variant:
		var lowered: Variant = expr(target) if expr_mode else value(target)
		return with_statement_id(lowered, name) if not expr_mode and OpenUISchemaCheck.is_element(lowered) else lowered)
	if unres.size() == unresolved_before:
		_memo[key] = result
		if check.partial_reads != reads_before: _memo_sensitive[key] = true
	check.statement_id = previous
	_visited.erase(name)
	return result


func _is_runtime_call(name: String) -> bool:
	return library.call_defs.has(name) or OpenUIParser.RESERVED.has(name)


func _call_value(node: Dictionary) -> Variant:
	var name: String = node.name
	if is_fn(node) and not _is_runtime_call(name):
		check.issue(name, "", "unknown-function")
		return null
	if OpenUIParser.RESERVED.has(name):
		check.issue(name, "", "inline-reserved")
		return null
	if _is_runtime_call(name):
		var lazy := _lazy_builtin(node, {})
		return lazy if not lazy.is_empty() else _runtime_call(node, {})
	if not library.components.has(name):
		check.issue(name, "", "unknown-component")
		return null
	var params: Array = library.components[name].params
	var props := {}
	var drop := false
	for i in mini(params.size(), node.args.size()):
		var param: Dictionary = params[i]
		var lowered: Variant = value(node.args[i])
		props[param.name] = lowered
		var next: Variant = check.validate(lowered, param.schema, name, "/" + param.name)
		if is_same(next, OpenUISchemaCheck.INVALID):
			next = OpenUISchemaCheck.resolve_invalid(param.required, param.has_default, param.default)
			if is_same(next, OpenUISchemaCheck.INVALID): drop = true
			elif is_same(next, OpenUISchemaCheck.UNDEFINED): props.erase(param.name)
		if not is_same(next, OpenUISchemaCheck.INVALID) and not is_same(next, OpenUISchemaCheck.UNDEFINED):
			props[param.name] = next
	if node.args.size() > params.size():
		check.issue(name, "", "excess-args", str(node.args.size() - params.size()))
	var still_invalid: Array = []
	for param in params:
		if param.required and (not props.has(param.name) or props[param.name] == null):
			if param.has_default: props[param.name] = param.default
			else: still_invalid.append(param)
	if not still_invalid.is_empty():
		for param in still_invalid:
			check.issue(name, "/" + param.name, "null-required" if props.has(param.name) else "missing-required")
		return null
	if drop: return null
	var dynamic := false
	for key in props:
		if contains_dynamic(props[key]):
			dynamic = true
			break
	return {"__el": true, "typeName": name, "props": props, "dynamic": dynamic, "statementId": "", "sid": check.statement_id}


## True when the value still holds something only the runtime can compute.
static func contains_dynamic(value: Variant) -> bool:
	if value is Array:
		for item in value:
			if contains_dynamic(item): return true
		return false
	if not value is Dictionary: return false
	if OpenUISchemaCheck.is_ast(value): return true
	if OpenUISchemaCheck.is_element(value): return value.dynamic
	if value.get("steps") is Array: return true
	for key in value:
		if contains_dynamic(value[key]): return true
	return false


## Each(array, name, template): the template's references to `name` stay as they are for the runtime.
func _lazy_builtin(node: Dictionary, scoped: Dictionary) -> Dictionary:
	var definition: Variant = library.call_defs.get(node.name)
	if definition == null or definition.kind != "function" or not definition.lazy or node.args.size() < 3: return {}
	var variable: Dictionary = node.args[1]
	var name: Variant = variable.n if variable.k == "ref" else (variable.v if variable.k == "lit" and variable.v is String else null)
	if name == null or str(name).is_empty(): return {}
	var inner := scoped.duplicate()
	inner[name] = true
	var args: Array = []
	for i in node.args.size(): args.append(node.args[i] if i == 1 else expr(node.args[i], inner))
	return {"k": "call", "name": node.name, "args": args, "at": node.get("at", false), "sid": check.statement_id}


## A built-in, library function, step or action call: args lowered, literal args checked against the schema.
func _runtime_call(node: Dictionary, scoped: Dictionary) -> Dictionary:
	var args: Array = []
	for arg in node.args: args.append(expr(arg, scoped))
	var lowered := {"k": "call", "name": node.name, "args": args, "at": node.get("at", false), "sid": check.statement_id}
	var definition: Variant = library.call_defs.get(node.name)
	if definition == null or definition.lazy: return lowered
	var mapped: Variant = _name_args(args, definition.params) if definition.builtin else _map_call_args(node.name, args, definition)
	if mapped != null:
		lowered.mapped = mapped
		return lowered
	if definition.kind == "action":
		return {"k": "call", "name": "Action", "args": [{"k": "array", "values": []}], "at": false, "sid": check.statement_id}
	return _LIT_NULL


static func _name_args(args: Array, params: Array) -> Dictionary:
	var named := {}
	for i in mini(params.size(), args.size()): named[params[i].name] = args[i]
	return named


## lang-core's mapCallArgs: literal arguments of a library function or action validated at parse time.
## Null when the call cannot run (it then evaluates to null, or to an empty action).
func _map_call_args(name: String, args: Array, definition: Dictionary) -> Variant:
	var params: Array = definition.params
	if args.size() > params.size(): check.issue(name, "", "excess-args", str(args.size() - params.size()))
	var mapped := _name_args(args, params)
	var invalid := false
	var errors_before := check.errors.size()
	for param in params:
		var argument: Variant = mapped.get(param.name)
		var literal := literal_value(argument) if argument != null else [null]
		if literal.is_empty(): continue
		if literal[0] == null:
			if not param.required or param.has_default: continue
			check.issue(name, "/" + param.name, "null-required" if argument != null else "missing-required")
			invalid = true
			continue
		var next: Variant = check.validate(literal[0], param.schema, name, "/" + param.name)
		if is_same(next, OpenUISchemaCheck.INVALID): next = OpenUISchemaCheck.resolve_invalid(param.required, param.has_default, param.default)
		if is_same(next, OpenUISchemaCheck.INVALID): invalid = true
		elif is_same(next, OpenUISchemaCheck.UNDEFINED): mapped.erase(param.name)
		elif not is_same(next, literal[0]): mapped[param.name] = to_literal_ast(next)
	if definition.kind == "action" and check.errors.size() > errors_before: invalid = true
	return null if invalid else mapped


## [value] when the AST is a literal (arrays and objects of literals included), else [].
static func literal_value(node: Dictionary) -> Array:
	match node.k:
		"lit": return [node.v]
		"array":
			var items: Array = []
			for item in node.values:
				var literal := literal_value(item)
				if literal.is_empty(): return []
				items.append(literal[0])
			return [items]
		"object":
			var object := {}
			for key in node.values:
				var literal := literal_value(node.values[key])
				if literal.is_empty(): return []
				object[key] = literal[0]
			return [object]
	return []


static func to_literal_ast(value: Variant) -> Dictionary:
	if value is Array:
		var values: Array = []
		for item in value: values.append(to_literal_ast(item))
		return {"k": "array", "values": values}
	if value is Dictionary:
		var values := {}
		for key in value: values[key] = to_literal_ast(value[key])
		return {"k": "object", "values": values}
	if value is String or value is int or value is float or value is bool: return {"k": "lit", "v": value}
	return {"k": "lit", "v": null}
