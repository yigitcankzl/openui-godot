class_name OpenUIWorldPartExtensions
extends RefCounted

const HOST_GROUP := "Host"

var _parts: Dictionary = {}


func register_part(name: String, script_or_scene: Variant, schema: Dictionary) -> bool:
	var type_name := name.strip_edges()
	if type_name.is_empty():
		push_warning("OpenUI world part registration ignored: empty name")
		return false
	var resource := _normalize_resource(script_or_scene)
	if resource == null:
		push_warning("OpenUI world part '%s' registration ignored: expected script or scene" % type_name)
		return false
	var normalized := _normalize_schema(type_name, schema)
	if normalized.is_empty():
		push_warning("OpenUI world part '%s' registration ignored: invalid schema" % type_name)
		return false
	_parts[type_name] = {
		"resource": resource,
		"signature": normalized.signature,
		"description": normalized.description,
		"schema": normalized.schema,
	}
	return true


func supports(type_name: String) -> bool:
	return _parts.has(type_name)


func create(type_name: String) -> Node3D:
	var entry: Dictionary = _parts.get(type_name, {})
	if entry.is_empty():
		return null
	var instance := _instantiate(entry.resource)
	return instance if instance is Node3D else null


func extend_spec(base_spec: Dictionary) -> Dictionary:
	var merged := base_spec.duplicate(true)
	var components: Dictionary = merged.get("components", {})
	var schema_root: Dictionary = merged.get("schema", {})
	var properties: Dictionary = schema_root.get("properties", {})
	var defs: Dictionary = schema_root.get("$defs", {})
	var groups: Array = schema_root.get("componentGroups", merged.get("componentGroups", []))
	for type_name in _sorted_part_names():
		var entry: Dictionary = _parts[type_name]
		components[type_name] = {
			"signature": str(entry.get("signature", "")),
			"description": str(entry.get("description", "")),
		}
		properties[type_name] = {"$ref": "#/$defs/%s" % type_name}
		defs[type_name] = (entry.get("schema", {}) as Dictionary).duplicate(true)
		groups = _upsert_group(groups, type_name)
	schema_root["properties"] = properties
	schema_root["$defs"] = defs
	merged["components"] = components
	merged["componentGroups"] = groups
	schema_root["componentGroups"] = groups
	merged["schema"] = schema_root
	return merged


func prompt_addendum() -> String:
	if _parts.is_empty():
		return ""
	var lines: Array[String] = [
		"Host-registered world parts:",
	]
	for type_name in _sorted_part_names():
		var entry: Dictionary = _parts[type_name]
		lines.append("- %s: %s" % [str(entry.get("signature", type_name + "()")), str(entry.get("description", "Custom host part."))])
	lines.append("Use these signatures exactly when the scene needs them.")
	return "\n".join(lines)


func _normalize_resource(script_or_scene: Variant) -> Resource:
	var value := script_or_scene
	if value is String:
		value = load(str(value))
	return value if value is GDScript or value is PackedScene else null


func _instantiate(resource: Resource) -> Variant:
	if resource is GDScript:
		return (resource as GDScript).new()
	if resource is PackedScene:
		return (resource as PackedScene).instantiate()
	return null


func _normalize_schema(type_name: String, schema: Dictionary) -> Dictionary:
	var data := schema.duplicate(true)
	var component_schema := data.get("schema", data)
	if not component_schema is Dictionary:
		return {}
	component_schema = (component_schema as Dictionary).duplicate(true)
	if component_schema.has("props"):
		component_schema["properties"] = (component_schema.get("props", {}) as Dictionary).duplicate(true)
		component_schema.erase("props")
	if not component_schema.has("type"):
		component_schema["type"] = "object"
	if not component_schema.has("properties"):
		component_schema["properties"] = {}
	if not component_schema.has("required"):
		component_schema["required"] = []
	if not component_schema.has("additionalProperties"):
		component_schema["additionalProperties"] = false
	var signature := str(data.get("signature", ""))
	if signature.is_empty():
		signature = _build_signature(type_name, component_schema)
	var description := str(data.get("description", "Custom host-registered world part."))
	return {"signature": signature, "description": description, "schema": component_schema}


func _build_signature(type_name: String, component_schema: Dictionary) -> String:
	var properties: Dictionary = component_schema.get("properties", {})
	var required_raw: Variant = component_schema.get("required", [])
	var required: Array[String] = []
	if required_raw is Array:
		for item in required_raw:
			required.append(str(item))
	var names := properties.keys()
	names.sort()
	var args: Array[String] = []
	for name_variant in names:
		var name := str(name_variant)
		var prop: Dictionary = properties.get(name, {})
		var required_flag := required.has(name)
		args.append("%s%s: %s" % [name, "" if required_flag else "?", _prop_type(name, prop)])
	return "%s(%s)" % [type_name, ", ".join(args)]


func _prop_type(name: String, prop: Dictionary) -> String:
	if name == "action":
		return "ActionExpression"
	var raw := prop.get("type")
	if raw is String and not str(raw).is_empty():
		return str(raw)
	if raw is Array:
		return "|".join(raw)
	return "any"


func _sorted_part_names() -> Array[String]:
	var names: Array[String] = []
	for key in _parts.keys():
		names.append(str(key))
	names.sort()
	return names


func _upsert_group(groups: Array, type_name: String) -> Array:
	var host_index := -1
	for index in groups.size():
		var entry: Variant = groups[index]
		if not entry is Dictionary:
			continue
		if str((entry as Dictionary).get("name", "")) == HOST_GROUP:
			host_index = index
			break
	if host_index < 0:
		groups.append({"name": HOST_GROUP, "components": [type_name]})
		return groups
	var host_group: Dictionary = (groups[host_index] as Dictionary).duplicate(true)
	var components: Array = host_group.get("components", [])
	if not components.has(type_name):
		components.append(type_name)
	host_group["components"] = components
	groups[host_index] = host_group
	return groups
