class_name OpenUISchemaCheck
extends RefCounted

## Validates values against JSON Schema fragments the way @openuidev/lang-core 1.3.0 does
## (src/parser/validation.ts): objects and arrays recurse with JSON-pointer paths, scalar leaves check
## type/enum, component elements get a position check only. Every violation is reported, then the edge rule
## applies: a schema default steps in, a required edge makes the parent invalid, an optional edge is pruned,
## array items are always pruned. Values are never mutated: the same value comes back when nothing changes.
##
## While the stream is partial (`partial`), enum membership and required object keys are not checked yet:
## more input may still complete them.

class Marker:
	extends RefCounted

## Returned for a value that cannot be used.
static var INVALID := Marker.new()
## JavaScript's `undefined`: an optional value that was pruned.
static var UNDEFINED := Marker.new()

const AST_KINDS := {"lit": true, "state": true, "ref": true, "array": true, "object": true, "binary": true, "unary": true, "ternary": true, "member": true, "index": true, "assign": true, "call": true, "ph": true, "rt": true}

var errors: Array = []
var partial := false
## How many checks so far depended on `partial` (an enum, or an object with required keys).
var partial_reads := 0
## Component names a slot may hold; empty for runtime checks, which never reject a component slot.
var components: Dictionary = {}
## The statement errors are reported against ("" for none).
var statement_id := ""
var warnings := false


static func is_ast(value: Variant) -> bool:
	return value is Dictionary and AST_KINDS.has(value.get("k"))


static func is_element(value: Variant) -> bool:
	return value is Dictionary and value.has("__el")


## The value an invalid edge resolves to: the schema default, INVALID for a required edge, else UNDEFINED.
static func resolve_invalid(required: bool, has_default: bool, default: Variant) -> Variant:
	if has_default: return default
	return INVALID if required else UNDEFINED


## Report an issue against the current statement.
func issue(component: String, path: String, code: String, detail := "") -> void:
	var error := {"source": "parser", "code": code, "component": component, "message": message(component, path, code, detail)}
	if not path.is_empty(): error.path = path
	if not statement_id.is_empty(): error.statementId = statement_id
	if warnings and code in ["type-mismatch", "missing-required", "null-required", "excess-args"]: error.severity = "warning"
	errors.append(error)


static func message(component: String, path: String, code: String, detail := "") -> String:
	match code:
		"type-mismatch": return "field \"%s\" expects %s" % [path, detail]
		"missing-required": return "missing required field \"%s\"" % path
		"null-required": return "required field \"%s\" cannot be null" % path
		"unknown-component": return "Unknown component \"%s\" — not found in catalog or builtins" % component
		"inline-reserved": return "%s() must be declared as a top-level statement, not used inline as a value" % component
		"excess-args": return "%s takes fewer args (%s excess dropped)" % [component, detail]
		"unknown-function": return "Unknown function \"@%s\": not a built-in or action step. The call evaluates to null" % component
		"query-cycle": return "Queries %s read each other's results, so none of them can run first. They do not run" % detail
		"no-root": return detail
	return code


## lang-core's validateSchemaValue: the value itself, a cleaned copy, or INVALID.
func validate(value: Variant, schema: Variant, component: String, path: String) -> Variant:
	if not schema is Dictionary: return value
	if value == null or is_ast(value): return value
	if is_element(value):
		if _composite(schema): return value
		if schema.get("type") is String or schema.get("enum") is Array or schema.has("const"):
			issue(component, path, "type-mismatch", "%s but got component \"%s\"" % [schema.get("type", "a literal value"), value.typeName])
			return INVALID
		return value
	if _composite(schema):
		if not _only_component_slot(schema): return value
		issue(component, path, "type-mismatch", "a component but got " + _js_type(value))
		return INVALID
	var type: Variant = schema.get("type")
	if type is String and type == "object": return _validate_object(value, schema, component, path)
	if type is String and type == "array": return _validate_array(value, schema, component, path)
	return INVALID if _leaf_mismatch(value, schema, component, path) else value


func _validate_object(value: Variant, schema: Dictionary, component: String, path: String) -> Variant:
	if not value is Dictionary:
		issue(component, path, "type-mismatch", "object but got " + _js_type(value))
		return INVALID
	var object: Dictionary = value
	var props: Dictionary = schema.properties if schema.get("properties") is Dictionary else {}
	var required: Array = schema.required if schema.get("required") is Array else []
	var out: Variant = null
	var invalid := false
	if not required.is_empty(): partial_reads += 1
	if not partial:
		for key in required:
			var present := object.has(key)
			if not present or object[key] == null:
				var property: Variant = props.get(key)
				if property is Dictionary and property.has("default"):
					if out == null: out = object.duplicate()
					out[key] = property.default
					continue
				issue(component, "%s/%s" % [path, key], "null-required" if present else "missing-required")
				invalid = true
	for key in props:
		if not object.has(key): continue
		var property: Variant = props[key]
		var next: Variant = validate(object[key], property, component, "%s/%s" % [path, key])
		if is_same(next, INVALID):
			var has_default: bool = property is Dictionary and property.has("default")
			next = resolve_invalid(required.has(key), has_default, property.get("default") if has_default else null)
			if is_same(next, INVALID):
				invalid = true
				continue
		if is_same(next, object[key]): continue
		if out == null: out = object.duplicate()
		if is_same(next, UNDEFINED): out.erase(key)
		else: out[key] = next
	if invalid: return INVALID
	return object if out == null else out


func _validate_array(value: Variant, schema: Dictionary, component: String, path: String) -> Variant:
	if not value is Array:
		issue(component, path, "type-mismatch", "array but got " + _js_type(value))
		return INVALID
	var items: Variant = schema.get("items")
	if not items is Dictionary: return value
	var out: Array = []
	var copied := false
	for i in value.size():
		var next: Variant = validate(value[i], items, component, "%s/%d" % [path, i])
		if not copied and not is_same(next, value[i]):
			out = value.slice(0, i)
			copied = true
		if copied and not is_same(next, INVALID): out.append(next)
	return out if copied else value


## lang-core's validateLeafValue: true when the scalar breaks its type or enum (enums wait while partial).
func _leaf_mismatch(value: Variant, schema: Dictionary, component: String, path: String) -> bool:
	var choices: Variant = null
	if schema.get("enum") is Array: choices = schema.enum
	elif schema.has("const"): choices = [schema.const]
	var expected := ""
	if choices == null:
		match schema.get("type"):
			"string": expected = "string"
			"number", "integer": expected = "number"
			"boolean": expected = "boolean"
			_: return false
	else:
		partial_reads += 1
		if partial: return false
	var actual := _typeof(value)
	if choices != null:
		if not actual in ["string", "number", "boolean"]: return false
		for choice in choices:
			if _typeof(choice) == actual and choice == value: return false
		issue(component, path, "type-mismatch", "one of %s but got %s" % [JSON.stringify(choices), JSON.stringify(value)])
		return true
	if expected != actual:
		issue(component, path, "type-mismatch", "%s but got %s" % [expected, _js_type(value)])
		return true
	return false


func _only_component_slot(schema: Dictionary) -> bool:
	var options: Variant = schema.get("anyOf", schema.get("oneOf", [schema]))
	if not options is Array or options.is_empty(): return false
	for option in options:
		var ref: Variant = option.get("$ref") if option is Dictionary else null
		if not ref is String or not components.has(str(ref).get_slice("/", str(ref).get_slice_count("/") - 1)): return false
	return true


static func _composite(schema: Dictionary) -> bool:
	return schema.has("$ref") or schema.has("anyOf") or schema.has("oneOf") or schema.has("allOf")


## JavaScript's typeof for a runtime value.
static func _typeof(value: Variant) -> String:
	if value is String: return "string"
	if value is int or value is float: return "number"
	if value is bool: return "boolean"
	return "object"


static func _js_type(value: Variant) -> String:
	return "array" if value is Array else _typeof(value)
