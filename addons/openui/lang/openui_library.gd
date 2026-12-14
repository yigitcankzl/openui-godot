class_name OpenUILibrary
extends RefCounted

## Compiled, order-preserving view of a LibrarySpec JSON document (lang-core's compileSchema): component
## params, library functions and actions, and the call registry that tells built-ins, steps, functions and
## actions apart. Shared data types (`$defs` that are not components) are inlined into param schemas.

## Built-in calls: name -> [kind, param names, lazy]. Lazy calls read their arguments as expressions.
const BUILTIN_CALLS := {
	"Count": ["function", ["array"], false],
	"First": ["function", ["array"], false],
	"Last": ["function", ["array"], false],
	"Sum": ["function", ["numbers"], false],
	"Avg": ["function", ["numbers"], false],
	"Min": ["function", ["numbers"], false],
	"Max": ["function", ["numbers"], false],
	"Sort": ["function", ["array", "field", "direction"], false],
	"Filter": ["function", ["array", "field", "operator", "value"], false],
	"Round": ["function", ["number", "decimals"], false],
	"Abs": ["function", ["number"], false],
	"Floor": ["function", ["number"], false],
	"Ceil": ["function", ["number"], false],
	"Each": ["function", ["array", "varName", "template"], true],
	"Run": ["action", ["ref"], true],
	"ToAssistant": ["action", ["message", "context"], false],
	"OpenUrl": ["action", ["url"], false],
	"Set": ["action", ["variable", "value"], true],
	"Reset": ["action", ["variable"], true],
	"Action": ["action", ["steps"], true],
}

var spec: Dictionary
var root_name: String
## name -> {params: [{name, required, schema, has_default, default}], signature, bindable}
var components: Dictionary = {}
## name -> {params: {params: [...]}, returns, schema}; `schema` is the raw params JSON schema.
var functions: Dictionary = {}
## name -> {params: {params: [...]}, schema}
var actions: Dictionary = {}
var implementations: Dictionary = {}
## Every callable name -> {kind: "function"|"action", params, builtin, lazy}.
var call_defs: Dictionary = {}


func _init(library_spec: Dictionary, host_functions: Dictionary = {}) -> void:
	spec = library_spec
	root_name = str(spec.get("root", ""))
	implementations = host_functions
	var schema: Dictionary = spec.get("schema", {})
	var component_names: Dictionary = schema.get("properties", {})
	var definitions: Dictionary = schema.get("$defs", {})
	var data_defs := {}
	var internal := RegEx.create_from_string("^__schema\\d+$")
	for name in definitions:
		if internal.search(str(name)) == null and not component_names.has(name): data_defs["#/$defs/" + str(name)] = definitions[name]
	for name in component_names:
		if not definitions.has(name): continue
		components[name] = _compile_params(definitions[name], data_defs)
		components[name].signature = str(spec.get("components", {}).get(name, {}).get("signature", ""))
		components[name].bindable = _bindable_props(components[name].signature)
	for name in BUILTIN_CALLS:
		var params: Array[Dictionary] = []
		for param in BUILTIN_CALLS[name][1]:
			params.append({"name": param, "required": name == "Action", "schema": {}, "has_default": false, "default": null})
		call_defs[name] = {"kind": BUILTIN_CALLS[name][0], "params": params, "builtin": true, "lazy": BUILTIN_CALLS[name][2]}
	for name in schema.get("functions", {}):
		var definition: Dictionary = schema.functions[name]
		var compiled := _compile_params(definition.get("params", {}), data_defs)
		functions[name] = {"params": compiled, "returns": definition.get("returns", {}), "schema": definition.get("params", {})}
		call_defs[name] = {"kind": "function", "params": compiled.params, "builtin": false, "lazy": false}
	for name in schema.get("actions", {}):
		var definition: Dictionary = schema.actions[name]
		var compiled := _compile_params(definition.get("params", {}), data_defs)
		actions[name] = {"params": compiled, "schema": definition.get("params", {})}
		call_defs[name] = {"kind": "action", "params": compiled.params, "builtin": false, "lazy": false}


## Props without the ones whose value is plainly the wrong type for the component's schema (a number,
## boolean or string param given something else). lang-core passes evaluated values through unchecked, so
## mid-stream `Item(name, stock.items` can hand `price` a whole list; renderers that convert with int()
## or bool() call this first.
func fit_props(type_name: String, props: Dictionary) -> Dictionary:
	var fitted := props
	for param in components.get(type_name, {}).get("params", []):
		var value: Variant = props.get(param.name)
		if value == null: continue
		var fits := true
		match param.schema.get("type"):
			"number", "integer": fits = value is int or value is float
			"boolean": fits = value is bool
			"string": fits = value is String
		if not fits:
			if fitted == props: fitted = props.duplicate()
			fitted.erase(param.name)
	return fitted


func component_names() -> Array:
	return components.keys()


func is_component_slot(schema: Dictionary) -> bool:
	# A union is a component slot only when every branch is a registered
	# component.  Mixed data/component unions (for example List's
	# `string | ListItem`) must keep their scalar values.
	if schema.has("$ref"):
		return components.has(ref_name(schema))
	for key in ["anyOf", "oneOf"]:
		if not schema.has(key) or not schema[key] is Array or schema[key].is_empty():
			continue
		for choice in schema[key]:
			if not choice is Dictionary or not is_component_slot(choice):
				return false
		return true
	return false


func ref_name(schema: Dictionary) -> String:
	var ref := str(schema.get("$ref", ""))
	return ref.get_file()


func _compile_params(definition: Dictionary, data_defs: Dictionary) -> Dictionary:
	var params: Array[Dictionary] = []
	var required: Array = definition.get("required", [])
	var properties: Dictionary = definition.get("properties", {})
	for name in properties:
		var schema: Variant = _inline_refs(properties[name], data_defs, {}) if not data_defs.is_empty() else properties[name]
		var has_default: bool = schema is Dictionary and schema.has("default")
		params.append({"name": name, "required": required.has(name), "schema": schema if schema is Dictionary else {}, "has_default": has_default, "default": schema.get("default") if has_default else null})
	return {"params": params}


## lang-core's inlineDataRefs: a `$ref` to a shared data type is replaced by that type (its siblings win).
func _inline_refs(node: Variant, defs: Dictionary, inlining: Dictionary) -> Variant:
	if node is Array:
		var items: Array = []
		for item in node: items.append(_inline_refs(item, defs, inlining))
		return items
	if not node is Dictionary: return node
	var ref: Variant = node.get("$ref")
	if ref is String:
		if not defs.has(ref) or inlining.has(ref): return node
		var nested := inlining.duplicate()
		nested[ref] = true
		var inlined: Variant = _inline_refs(defs[ref], defs, nested)
		var merged: Dictionary = inlined.duplicate() if inlined is Dictionary else {}
		for key in node:
			if key != "$ref": merged[key] = node[key]
		return merged
	var copy := {}
	for key in node: copy[key] = _inline_refs(node[key], defs, inlining)
	return copy


func _bindable_props(signature: String) -> Dictionary:
	var result := {}
	var regex := RegEx.new()
	regex.compile("(\\w+)\\??:\\s*\\$binding<")
	for match in regex.search_all(signature):
		result[match.get_string(1)] = true
	return result
