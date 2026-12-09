class_name OpenUILibrary
extends RefCounted

## Compiled, order-preserving view of a LibrarySpec JSON document.

var spec: Dictionary
var root_name: String
var components: Dictionary = {}
var functions: Dictionary = {}
var actions: Dictionary = {}
var implementations: Dictionary = {}


func _init(library_spec: Dictionary, host_functions: Dictionary = {}) -> void:
	spec = library_spec
	root_name = str(spec.get("root", ""))
	implementations = host_functions
	var schema: Dictionary = spec.get("schema", {})
	var component_names: Dictionary = schema.get("properties", {})
	var definitions: Dictionary = schema.get("$defs", {})
	for name in component_names:
		var definition: Dictionary = definitions.get(name, {})
		components[name] = _compile_params(definition)
		components[name].signature = str(spec.get("components", {}).get(name, {}).get("signature", ""))
		components[name].bindable = _bindable_props(components[name].signature)
	for name in schema.get("functions", {}):
		var definition: Dictionary = schema.functions[name]
		functions[name] = {"params": _compile_params(definition.get("params", {})), "returns": definition.get("returns", {})}
	for name in schema.get("actions", {}):
		actions[name] = {"params": _compile_params(schema.actions[name].get("params", {}))}


func component_names() -> Array:
	return components.keys()


func is_component_slot(schema: Dictionary) -> bool:
	var refs: Array[String] = []
	_collect_refs(schema, refs)
	if refs.is_empty():
		return false
	for ref in refs:
		if not components.has(ref):
			return false
	return true


func ref_name(schema: Dictionary) -> String:
	var ref := str(schema.get("$ref", ""))
	return ref.get_file()


func _compile_params(definition: Dictionary) -> Dictionary:
	var params: Array[Dictionary] = []
	var required: Array = definition.get("required", [])
	for name in definition.get("properties", {}):
		var schema: Dictionary = definition.properties[name]
		params.append({"name": name, "required": required.has(name), "schema": schema, "has_default": schema.has("default"), "default": schema.get("default")})
	return {"params": params}


func _bindable_props(signature: String) -> Dictionary:
	var result := {}
	var regex := RegEx.new()
	regex.compile("(\\w+)\\??:\\s*\\$binding<")
	for match in regex.search_all(signature):
		result[match.get_string(1)] = true
	return result


func _collect_refs(schema: Variant, out: Array[String]) -> void:
	if not schema is Dictionary:
		return
	if schema.has("$ref"):
		out.append(ref_name(schema))
	for choice in schema.get("anyOf", []):
		_collect_refs(choice, out)
