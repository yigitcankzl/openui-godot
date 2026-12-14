class_name OpenUIEvaluator
extends RefCounted

## Runtime evaluation of materialized OpenUI Lang, a port of @openuidev/lang-core 1.3.0's evaluator.ts,
## evaluate-prop.ts, evaluate-tree.ts and built-in functions, with JavaScript's value semantics.
##
## `element()` evaluates the props of an element node (and of the elements inside them) against `state`
## and the query/mutation results; `summarize()` turns the evaluated tree into what renderers consume:
## {type, props} nodes (null props left out), {actions: [{action, args}]} for action props and
## {"$binding": "$name"} for two-way bound props.

const _ACTION_NAMES := {"continue_conversation": "ToAssistant", "open_url": "OpenUrl", "set": "Set", "reset": "Reset", "run": "Run"}

var library: OpenUILibrary
## $name -> value (the runtime store).
var state: Dictionary = {}
## Query statement id -> its defaults AST (or null); mutation statement ids.
var queries: Dictionary = {}
var mutations: Dictionary = {}
## Results the host fetched: statement id -> value.
var runtime_values: Dictionary = {}
## Library functions and actions may run (false for state defaults, which only see built-ins).
var host_calls := true
## Runtime errors land here: {source: "runtime", code: "runtime-error", component, statementId, message}.
var errors: Array = []
## Add `statementId` to summarized nodes (the statement that wrote each component).
var provenance := false
## A missing member or index gives OpenUISchemaCheck.UNDEFINED instead of null (JavaScript's undefined,
## which JSON leaves out): state defaults need the difference, everything else reads it as null.
var keep_undefined := false
var _report: Variant = null # the element whose props are being evaluated, or null: no reporting
var _scope: Array[Dictionary] = []


func _init(compiled: OpenUILibrary) -> void:
	library = compiled


# ─── Element tree (evaluate-tree.ts) ───

## The element with every prop evaluated; elements without dynamic props come back as they are.
func element(node: Dictionary) -> Dictionary:
	if not node.dynamic: return node
	var bindable: Dictionary = library.components.get(node.typeName, {}).get("bindable", {})
	var previous: Variant = _report
	_report = node
	var props := {}
	for key in node.props: props[key] = _prop(node.props[key], bindable.has(key))
	_report = previous
	var evaluated := node.duplicate()
	evaluated.props = props
	return evaluated


func _prop(value: Variant, reactive: bool) -> Variant:
	var result: Variant = _prop_value(value, reactive)
	return _own_steps(result) if _is_plan(result) else result


func _prop_value(value: Variant, reactive: bool) -> Variant:
	if not (value is Dictionary or value is Array): return value
	if value is Array:
		var items: Array = []
		for item in value: items.append(_prop(item, reactive))
		return items
	if _is_reactive(value): return value if reactive else state.get(value.target)
	if OpenUISchemaCheck.is_ast(value):
		if value.k == "state" and reactive: return reactive_assign(value.n)
		var result: Variant = evaluate(value)
		if OpenUISchemaCheck.is_element(result): return element(result)
		if result is Array:
			var items: Array = []
			for item in result: items.append(element(item) if OpenUISchemaCheck.is_element(item) else item)
			return items
		if _is_reactive(result) and not reactive: return state.get(result.target)
		return result
	if OpenUISchemaCheck.is_element(value): return element(value)
	if _is_plan(value): return value
	var nested := false
	for key in value:
		if value[key] is Dictionary or value[key] is Array:
			nested = true
			break
	if not nested: return value
	var object := {}
	for key in value: object[key] = _prop(value[key], reactive)
	return object


static func reactive_assign(target: String, expression: Variant = null) -> Dictionary:
	return {"__reactive": "assign", "target": target, "expr": expression if expression != null else {"k": "state", "n": "$value"}}


static func _is_reactive(value: Variant) -> bool:
	return value is Dictionary and value.get("__reactive") == "assign"


static func _is_plan(value: Variant) -> bool:
	return value is Dictionary and value.get("steps") is Array


## Custom-action steps only count when a real call made them; data cannot pose as one.
static func _own_steps(plan: Dictionary) -> Dictionary:
	for step in plan.steps:
		if step is Dictionary and step.get("type") == "custom_action" and not step.has("__own"):
			var kept: Array = plan.steps.filter(func(s: Variant) -> bool: return not (s is Dictionary and s.get("type") == "custom_action" and not s.has("__own")))
			var copy := plan.duplicate()
			copy.steps = kept
			return copy
	return plan


# ─── Expressions (evaluator.ts) ───

func evaluate(node: Dictionary) -> Variant:
	match node.k:
		"lit": return node.v
		"ph": return null
		"state":
			var value: Variant = state.get(node.n)
			return null if _undefined(value) else value
		"ref", "rt": return _resolve_ref(node.n)
		"array":
			var items: Array = []
			for item in node.values: items.append(evaluate(item))
			return items
		"object":
			var object := {}
			for key in node.values: object[key] = evaluate(node.values[key])
			return object
		"call": return _call(node)
		"binary": return _binary(node)
		"unary":
			if node.op == "!": return not truthy(evaluate(node.value))
			return -to_number(evaluate(node.value))
		"ternary": return evaluate(node.yes) if truthy(evaluate(node.condition)) else evaluate(node.no)
		"member": return _defined(_member(evaluate(node.object), node.field))
		"index": return _defined(_index(evaluate(node.object), evaluate(node.index)))
		"assign": return reactive_assign(node.target, node.value)
	return null


func _resolve_ref(name: String) -> Variant:
	for i in range(_scope.size() - 1, -1, -1):
		if _scope[i].has(name): return _scope[i][name]
	if queries.has(name):
		if runtime_values.has(name): return runtime_values[name]
		return evaluate_outside(queries[name]) if queries[name] != null else null
	if mutations.has(name):
		if runtime_values.has(name): return runtime_values[name]
		return {"status": "idle", "data": null, "error": null}
	return null


## Evaluate with no loop scope and no error reporting (query defaults, Set values in summaries).
func evaluate_outside(node: Dictionary) -> Variant:
	var scope := _scope
	var report: Variant = _report
	_scope = []
	_report = null
	var result: Variant = evaluate(node)
	_scope = scope
	_report = report
	return result


func _call(node: Dictionary) -> Variant:
	var name: String = node.name
	if OpenUIParser.BUILTINS.has(name):
		if name == "Each": return _each(node.args)
		return _builtin(name, _evaluate_args(node, library.call_defs[name].params))
	if OpenUIParser.STEPS.has(name): return _action_call(node)
	if host_calls and library.functions.has(name): return _call_function(name, node)
	if host_calls and library.actions.has(name):
		var schema: Dictionary = library.actions[name].schema
		var args := _call_args(node, schema)
		if _misses_required(args, schema): return {"steps": []}
		var params: Variant = _check_value(args, schema, name, "", true)
		if is_same(params, OpenUISchemaCheck.INVALID): return {"steps": []}
		return {"steps": [{"type": "custom_action", "name": name, "params": params, "__own": true}]}
	if node.has("mapped"):
		var bindable: Dictionary = library.components.get(name, {}).get("bindable", {})
		var props := {}
		for key in node.mapped:
			var value: Dictionary = node.mapped[key]
			if value.k == "state" and bindable.has(key): props[key] = reactive_assign(value.n)
			elif value.k == "state": props[key] = state.get(value.n)
			else: props[key] = evaluate(value)
		return {"__el": true, "typeName": name, "props": props, "dynamic": true, "statementId": "", "sid": node.get("sid", "")}
	return null


func _evaluate_args(node: Dictionary, params: Array) -> Dictionary:
	var named: Dictionary = node.get("mapped", {})
	if not node.has("mapped"):
		for i in mini(params.size(), node.args.size()): named[params[i].name] = node.args[i]
	var args := {}
	for key in named: args[key] = evaluate(named[key])
	return args


## A library function's or action's args; an explicit null for an optional param is left out.
func _call_args(node: Dictionary, schema: Dictionary) -> Dictionary:
	var params: Array[Dictionary] = []
	for name in schema.get("properties", {}): params.append({"name": name})
	var args := _evaluate_args(node, params)
	var required: Array = schema.get("required", [])
	for key in args.keys():
		if args[key] == null and not required.has(key): args.erase(key)
	return args


static func _misses_required(args: Dictionary, schema: Dictionary) -> bool:
	var properties: Dictionary = schema.get("properties", {})
	for key in schema.get("required", []):
		var property: Variant = properties.get(key)
		if args.get(key) == null and not (property is Dictionary and property.has("default")): return true
	return false


func _check_value(value: Variant, schema: Variant, name: String, path: String, strict := false) -> Variant:
	var check := OpenUISchemaCheck.new()
	var checked: Variant = check.validate(value, schema, name, path)
	for error in check.errors: _report_error("@%s: %s" % [name, error.message])
	return OpenUISchemaCheck.INVALID if strict and not check.errors.is_empty() else checked


func _report_error(message: String) -> void:
	if _report == null: return
	var error := {"source": "runtime", "code": "runtime-error", "component": _report.typeName, "message": message}
	if not str(_report.statementId).is_empty(): error.statementId = _report.statementId
	errors.append(error)


func _call_function(name: String, node: Dictionary) -> Variant:
	var definition: Dictionary = library.functions[name]
	var raw := _call_args(node, definition.schema)
	if _misses_required(raw, definition.schema): return null
	var args: Variant = _check_value(raw, definition.schema, name, "")
	if is_same(args, OpenUISchemaCheck.INVALID): return null
	var implementation: Variant = library.implementations.get(name)
	if not implementation is Callable or not implementation.is_valid():
		_report_error("@%s threw: not implemented" % name)
		return null
	var result: Variant = implementation.call(args)
	if definition.returns is Dictionary and definition.returns.is_empty(): return result
	var checked: Variant = _check_value(result, definition.returns, name, "/returns")
	return null if is_same(checked, OpenUISchemaCheck.INVALID) else checked


# ─── Actions ───

func _action_call(node: Dictionary) -> Dictionary:
	var name: String = node.name
	var args: Array = node.args
	if name == "Action":
		var list: Variant = evaluate(args[0]) if not args.is_empty() else []
		var steps: Array = []
		for item in (list if list is Array else []):
			if _is_plan(item): steps.append_array(item.steps)
			elif item is Dictionary and (item.has("type") or OpenUISchemaCheck.is_element(item)): steps.append(item)
		return _own_steps({"steps": steps})
	var step: Variant = null
	match name:
		"ToAssistant":
			var values := _evaluate_args(node, library.call_defs[name].params)
			step = {"type": "continue_conversation", "message": js_string(values.get("message")) if values.get("message") != null else "", "context": values.get("context")}
		"OpenUrl":
			var values := _evaluate_args(node, library.call_defs[name].params)
			step = {"type": "open_url", "url": js_string(values.get("url")) if values.get("url") != null else ""}
		"Run":
			if not args.is_empty() and args[0].k == "rt": step = {"type": "run", "statementId": args[0].n, "refType": args[0].refType}
		"Set":
			if args.size() >= 2 and args[0].k == "state": step = {"type": "set", "target": args[0].n, "valueAST": args[1]}
		"Reset":
			var targets: Array = []
			for arg in args:
				if arg.k == "state": targets.append(arg.n)
			if not targets.is_empty(): step = {"type": "reset", "targets": targets}
	return {"steps": [step] if step != null else []}


# ─── Built-in functions (builtins.ts) ───

func _each(args: Array) -> Array:
	if args.size() < 3: return []
	var values: Variant = evaluate(args[0])
	if not values is Array: return []
	var variable: Dictionary = args[1]
	var name: Variant = variable.n if variable.k == "ref" else (variable.v if variable.k == "lit" and variable.v is String else null)
	if name == null or str(name).is_empty(): return []
	var result: Array = []
	for item in values:
		_scope.append({name: item})
		result.append(evaluate(substitute(args[2], name, item)))
		_scope.pop_back()
	return result


## The template with every reference to the loop variable replaced by the item's value.
static func substitute(node: Dictionary, name: String, value: Variant) -> Dictionary:
	match node.k:
		"ref": return OpenUIMaterializer.to_literal_ast(value) if node.n == name else node
		"member":
			var object := substitute(node.object, name, value)
			if object.k == "object" and object.values.has(node.field): return object.values[node.field]
			return {"k": "member", "object": object, "field": node.field}
		"index": return {"k": "index", "object": substitute(node.object, name, value), "index": substitute(node.index, name, value)}
		"binary": return {"k": "binary", "op": node.op, "left": substitute(node.left, name, value), "right": substitute(node.right, name, value)}
		"unary": return {"k": "unary", "op": node.op, "value": substitute(node.value, name, value)}
		"ternary": return {"k": "ternary", "condition": substitute(node.condition, name, value), "yes": substitute(node.yes, name, value), "no": substitute(node.no, name, value)}
		"array":
			var values: Array = []
			for item in node.values: values.append(substitute(item, name, value))
			return {"k": "array", "values": values}
		"object":
			var values := {}
			for key in node.values: values[key] = substitute(node.values[key], name, value)
			return {"k": "object", "values": values}
		"call":
			var copy := node.duplicate()
			var args: Array = []
			for arg in node.args: args.append(substitute(arg, name, value))
			copy.args = args
			if node.has("mapped"):
				var mapped := {}
				for key in node.mapped: mapped[key] = substitute(node.mapped[key], name, value)
				copy.mapped = mapped
			return copy
		"assign": return {"k": "assign", "target": node.target, "value": substitute(node.value, name, value)}
	return node


func _builtin(name: String, args: Dictionary) -> Variant:
	match name:
		"Count": return args.array.size() if args.get("array") is Array else 0
		"First": return args.array[0] if args.get("array") is Array and not args.array.is_empty() else null
		"Last": return args.array.back() if args.get("array") is Array and not args.array.is_empty() else null
		"Sum": return _sum(args.numbers) if args.get("numbers") is Array else 0
		"Avg": return _sum(args.numbers) / args.numbers.size() if args.get("numbers") is Array and not args.numbers.is_empty() else 0
		"Min", "Max":
			var numbers: Variant = args.get("numbers")
			if not numbers is Array or numbers.is_empty(): return 0
			var result := to_number(numbers[0])
			for item in numbers: result = minf(result, to_number(item)) if name == "Min" else maxf(result, to_number(item))
			return result
		"Sort": return _sort(args.get("array"), args.get("field"), args.get("direction"))
		"Filter": return _filter(args.get("array"), args.get("field"), args.get("operator"), args.get("value"))
		"Round":
			var factor := pow(10.0, to_number(args.decimals) if args.get("decimals") != null else 0.0)
			return _elementwise(args.get("number"), func(n: float) -> float: return floor(n * factor + 0.5) / factor)
		"Abs": return _elementwise(args.get("number"), func(n: float) -> float: return absf(n))
		"Floor": return _elementwise(args.get("number"), func(n: float) -> float: return floor(n))
		"Ceil": return _elementwise(args.get("number"), func(n: float) -> float: return ceil(n))
	return null


static func _sum(values: Array) -> float:
	var total := 0.0
	for item in values: total += to_number(item)
	return total


static func _elementwise(value: Variant, operation: Callable) -> Variant:
	if value is Array:
		var result: Array = []
		for item in value: result.append(_elementwise(item, operation))
		return result
	return operation.call(to_number(value))


static func _field(value: Variant, path: String) -> Variant:
	if path.is_empty() or _nullish(value): return null
	var current: Variant = value
	for part in path.split("."):
		if _nullish(current): return null
		current = _key(current, part)
	return null if _undefined(current) else current


static func _filter(input: Variant, field: Variant, operator: Variant, target: Variant) -> Array:
	if not input is Array: return []
	var path := js_string(field) if field != null else ""
	var op := js_string(operator) if operator != null else "=="
	var result: Array = []
	for item in input:
		var value: Variant = _field(item, path) if not path.is_empty() else item
		var keep := false
		match op:
			"==": keep = loose_equal(value, target)
			"!=": keep = not loose_equal(value, target)
			">": keep = to_number(value) > to_number(target)
			"<": keep = to_number(value) < to_number(target)
			">=": keep = to_number(value) >= to_number(target)
			"<=": keep = to_number(value) <= to_number(target)
			"contains": keep = (js_string(value) if value != null else "").contains(js_string(target) if target != null else "")
		if keep: result.append(item)
	return result


static func _sort(input: Variant, field: Variant, direction: Variant) -> Variant:
	if not input is Array: return input
	var path := js_string(field) if field != null else ""
	var descending := (js_string(direction) if direction != null else "asc") == "desc"
	var decorated: Array = []
	for i in input.size(): decorated.append([input[i], i])
	decorated.sort_custom(func(a: Array, b: Array) -> bool:
		var av: Variant = _field(a[0], path) if not path.is_empty() else a[0]
		var bv: Variant = _field(b[0], path) if not path.is_empty() else b[0]
		var comparison := 0.0
		if _numeric(av) and _numeric(bv): comparison = to_number(av) - to_number(bv)
		else: comparison = _locale_compare(js_string(av) if av != null else "", js_string(bv) if bv != null else "")
		if descending: comparison = -comparison
		if comparison == 0.0: return a[1] < b[1]
		return comparison < 0.0)
	var result: Array = []
	for item in decorated: result.append(item[0])
	return result


static func _numeric(value: Variant) -> bool:
	return value is int or value is float or (value is String and not value.is_empty() and not is_nan(js_number(value)))


## An approximation of String.prototype.localeCompare: case-insensitive first, then lower case first.
static func _locale_compare(a: String, b: String) -> float:
	var ka := a.to_lower().replace("é", "e").replace("É", "e")
	var kb := b.to_lower().replace("é", "e").replace("É", "e")
	if ka != kb: return -1.0 if ka < kb else 1.0
	if a == b: return 0.0
	return 1.0 if a < b else -1.0


# ─── Operators ───

func _binary(node: Dictionary) -> Variant:
	var left: Variant = evaluate(node.left)
	if node.op == "&&": return evaluate(node.right) if truthy(left) else left
	if node.op == "||": return left if truthy(left) else evaluate(node.right)
	var right: Variant = evaluate(node.right)
	match node.op:
		"+":
			if left is String or right is String:
				return ("" if _nullish(left) else js_string(left)) + ("" if _nullish(right) else js_string(right))
			return to_number(left) + to_number(right)
		"-": return to_number(left) - to_number(right)
		"*": return to_number(left) * to_number(right)
		"/": return 0 if to_number(right) == 0.0 else to_number(left) / to_number(right)
		"%": return 0 if to_number(right) == 0.0 else fmod(to_number(left), to_number(right))
		"==": return loose_equal(left, right)
		"!=": return not loose_equal(left, right)
		">": return to_number(left) > to_number(right)
		"<": return to_number(left) < to_number(right)
		">=": return to_number(left) >= to_number(right)
		"<=": return to_number(left) <= to_number(right)
	return null


func _defined(value: Variant) -> Variant:
	return null if _undefined(value) and not keep_undefined else value


static func _undefined(value: Variant) -> bool:
	return value is Object and is_same(value, OpenUISchemaCheck.UNDEFINED)


static func _nullish(value: Variant) -> bool:
	return value == null or _undefined(value)


static func _member(object: Variant, field: String) -> Variant:
	if _nullish(object): return null
	if object is Array:
		if field == "length": return object.size()
		var values: Array = []
		for item in object:
			var value: Variant = _key(item, field) if not _nullish(item) else null
			values.append(null if _undefined(value) else value)
		return values
	return _key(object, field)


static func _index(object: Variant, index: Variant) -> Variant:
	if _nullish(object) or _nullish(index): return null
	if object is Array:
		var position := to_number(index)
		if position != floor(position) or position < 0 or position >= object.size(): return OpenUISchemaCheck.UNDEFINED
		return object[int(position)]
	return _key(object, js_string(index))


## JavaScript's `value[key]` on a runtime value; OpenUISchemaCheck.UNDEFINED where JavaScript gives undefined.
static func _key(value: Variant, key: String) -> Variant:
	if value is Dictionary: return value[key] if value.has(key) else OpenUISchemaCheck.UNDEFINED
	if value is Array or value is String:
		var size: int = value.length() if value is String else value.size()
		if key == "length": return size
		if key.is_valid_int() and str(key.to_int()) == key and key.to_int() >= 0 and key.to_int() < size: return value[key.to_int()]
	return OpenUISchemaCheck.UNDEFINED


# ─── JavaScript value semantics ───

static func truthy(value: Variant) -> bool:
	if _nullish(value): return false
	if value is bool: return value
	if value is int: return value != 0
	if value is float: return value != 0.0 and not is_nan(value)
	if value is String: return not value.is_empty()
	return true


## lang-core's toNumber: numbers as they are, numeric strings parsed (else 0), booleans 1/0, anything else 0.
static func to_number(value: Variant) -> float:
	if value is int or value is float: return float(value)
	if value is String:
		var number := js_number(value)
		return 0.0 if is_nan(number) else number
	if value is bool: return 1.0 if value else 0.0
	return 0.0


## JavaScript's Number(string).
static func js_number(text: String) -> float:
	var trimmed := OpenUILexer.js_trim(text)
	if trimmed.is_empty(): return 0.0
	var body := trimmed.trim_prefix("+").trim_prefix("-") if trimmed.length() > 1 else trimmed
	var sign := -1.0 if trimmed.begins_with("-") else 1.0
	if body == "Infinity": return sign * INF
	if trimmed == body and body.length() > 2 and body[0] == "0" and "xXoObB".contains(body[1]):
		var digits := body.substr(2)
		var base: int = {"x": 16, "o": 8, "b": 2}[body[1].to_lower()]
		var total := 0.0
		for c in digits.to_lower():
			var digit := "0123456789abcdef".find(c)
			if digit < 0 or digit >= base: return NAN
			total = total * base + digit
		return total
	var regex := RegEx.create_from_string("^[+-]?(\\d+\\.?\\d*|\\.\\d+)([eE][+-]?\\d+)?$")
	if regex.search(trimmed) == null: return NAN
	return trimmed.to_float()


## JavaScript's String(value) for runtime values.
static func js_string(value: Variant) -> String:
	if value == null: return "null"
	if _undefined(value): return "undefined"
	if value is String: return value
	if value is bool: return "true" if value else "false"
	if value is int: return str(value)
	if value is float: return js_number_string(value)
	if value is Array:
		var parts: Array[String] = []
		for item in value: parts.append("" if _nullish(item) else js_string(item))
		return ",".join(parts)
	return "[object Object]"


static func js_number_string(value: float) -> String:
	if is_nan(value): return "NaN"
	if is_inf(value): return "Infinity" if value > 0 else "-Infinity"
	if value == floor(value) and absf(value) < 1e21: return str(int(value)) if absf(value) < 9.0e18 else String.num(value, 0)
	for decimals in range(1, 18):
		var text := String.num(value, decimals)
		if text.to_float() == value: return text
	return str(value)


## JavaScript's `==`.
static func loose_equal(left: Variant, right: Variant) -> bool:
	if _nullish(left) or _nullish(right): return _nullish(left) and _nullish(right)
	var lt := OpenUISchemaCheck._typeof(left)
	var rt := OpenUISchemaCheck._typeof(right)
	if lt == "object" and rt == "object": return is_same(left, right)
	if lt == rt: return left == right
	if lt == "boolean": return loose_equal(1 if left else 0, right)
	if rt == "boolean": return loose_equal(left, 1 if right else 0)
	if lt == "object": return loose_equal(js_string(left), right)
	if rt == "object": return loose_equal(left, js_string(right))
	var a := js_number(left) if left is String else float(left)
	var b := js_number(right) if right is String else float(right)
	return a == b


# ─── Summaries (what renderers consume) ───

## The evaluated tree as {type, props}; action plans as {actions}, bound props as {"$binding"}.
func summarize(value: Variant) -> Variant:
	if value is float:
		if is_nan(value) or is_inf(value): return null
		return 0.0 if value == 0.0 else value # JSON has no -0
	if not (value is Dictionary or value is Array): return value
	if value is Array:
		var items: Array = []
		for item in value: items.append(summarize(item))
		return items
	if OpenUISchemaCheck.is_element(value):
		var cached: Variant = value.get("_summary")
		if cached != null: return cached
		var props := {}
		for key in value.props:
			var summary: Variant = summarize(value.props[key])
			if summary != null: props[key] = summary
		var node := {"type": value.typeName, "props": props}
		if provenance:
			var id: String = value.statementId if not str(value.statementId).is_empty() else value.sid
			if not id.is_empty(): node.statementId = id
		if not value.dynamic: value._summary = node
		return node
	if value.get("steps") is Array:
		var actions: Array = []
		for step in value.steps: actions.append(_summarize_step(step))
		return {"actions": actions}
	if _is_reactive(value): return {"$binding": value.target}
	var object := {}
	for key in value: object[key] = summarize(value[key])
	return object


func _summarize_step(step: Variant) -> Dictionary:
	var type: Variant = step.get("type") if step is Dictionary else null
	match type:
		"continue_conversation": return {"action": "ToAssistant", "args": [step.message] if step.context == null else [step.message, step.context]}
		"open_url": return {"action": "OpenUrl", "args": [step.url]}
		"set": return {"action": "Set", "args": [step.target, evaluate_outside(step.valueAST)]}
		"reset": return {"action": "Reset", "args": step.targets}
		"run": return {"action": "Run", "args": [step.statementId]}
	var params: Dictionary = step.get("params", {}) if step is Dictionary and step.get("params") is Dictionary else {}
	var name: Variant = step.get("name") if step is Dictionary else null
	var keys: Array = []
	if name != null and library.actions.has(name):
		for param in library.actions[name].params.params: keys.append(param.name)
	else:
		keys = params.keys()
	var args: Array = []
	for key in keys: args.append(summarize(params.get(key)))
	var summary := {"args": args}
	if name != null: summary = {"action": name, "args": args}
	return summary
