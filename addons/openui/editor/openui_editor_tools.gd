class_name OpenUIEditorTools
extends RefCounted

## Pure editor tool logic (no editor UI needed): scene queries and undoable property mutations.
## `undo` is an EditorUndoRedoManager (or any object with the same create_action API); null applies directly.

const SIMPLE_TYPES := [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_STRING_NAME, TYPE_COLOR, TYPE_VECTOR2, TYPE_VECTOR3]
const CORE_PROPERTIES := {
	"Node2D": ["position", "rotation_degrees", "scale"],
	"Node3D": ["position", "rotation_degrees", "scale"],
	"CanvasItem": ["visible", "modulate"],
	"Light3D": ["light_energy", "light_color"],
	"Label": ["text"],
}
const COLOR_FIELD_SIGNATURE := "ColorField(color: $binding<string>, label?: string)"


## The registry for editor panels: the Intelligent UI library plus ColorField (a color picker).
static func make_registry() -> OpenUIComponentRegistry:
	var registry := OpenUIComponentRegistry.from_file("res://addons/openui/library/intelligent_ui.spec.json")
	var spec := registry.spec
	spec.components["ColorField"] = {"signature": COLOR_FIELD_SIGNATURE, "description": "Color picker; value is a hex string like #ff8800."}
	var schema: Dictionary = spec.schema
	schema.properties["ColorField"] = {"$ref": "#/$defs/ColorField"}
	schema["$defs"]["ColorField"] = {
		"type": "object",
		"properties": {"color": {"type": "string"}, "label": {"type": "string"}},
		"required": ["color"],
		"additionalProperties": false,
	}
	return registry


static func find_node(root: Node, path: String) -> Node:
	if root == null: return null
	var clean := path.strip_edges()
	if clean.is_empty() or clean == "." or clean == root.name: return root
	if clean.begins_with(str(root.get_path()) + "/"): clean = clean.trim_prefix(str(root.get_path()) + "/")
	return root.get_node_or_null(NodePath(clean))


static func to_json_value(value: Variant) -> Variant:
	match typeof(value):
		TYPE_COLOR: return "#" + (value as Color).to_html(value.a < 1.0)
		TYPE_VECTOR2: return [snappedf(value.x, 0.001), snappedf(value.y, 0.001)]
		TYPE_VECTOR3: return [snappedf(value.x, 0.001), snappedf(value.y, 0.001), snappedf(value.z, 0.001)]
		TYPE_FLOAT: return snappedf(value, 0.0001)
		TYPE_STRING_NAME: return str(value)
	return value


## Coerces JSON-ish input ("#ff0000", [1, 2], "3") to the type of the node's current property value.
static func coerce(current: Variant, value: Variant) -> Variant:
	match typeof(current):
		TYPE_BOOL:
			if value is String: return str(value).to_lower() in ["true", "1", "yes", "on"]
			return bool(value)
		TYPE_INT: return int(roundf(float(value))) if (value is float or value is int or str(value).is_valid_float()) else current
		TYPE_FLOAT: return float(value) if (value is float or value is int or str(value).is_valid_float()) else current
		TYPE_STRING: return str(value)
		TYPE_STRING_NAME: return StringName(str(value))
		TYPE_COLOR:
			if value is Color: return value
			if value is Array and value.size() >= 3: return Color(float(value[0]), float(value[1]), float(value[2]), float(value[3]) if value.size() > 3 else 1.0)
			var parsed := Color.from_string(str(value), Color(0, 0, 0, -1))
			return current if parsed.a < 0.0 else parsed
		TYPE_VECTOR2:
			if value is Array and value.size() >= 2: return Vector2(float(value[0]), float(value[1]))
			return current
		TYPE_VECTOR3:
			if value is Array and value.size() >= 3: return Vector3(float(value[0]), float(value[1]), float(value[2]))
			return current
	return current


static func describe_node(node: Node, root: Node) -> Dictionary:
	var properties := {}
	var ranges := {}
	var wanted: Array[String] = []
	for entry: Dictionary in node.get_property_list():
		var usage := int(entry.usage)
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_EDITOR and SIMPLE_TYPES.has(int(entry.type)):
			wanted.append(str(entry.name))
			if int(entry.hint) == PROPERTY_HINT_RANGE:
				var bits := str(entry.hint_string).split(",")
				if bits.size() >= 2: ranges[str(entry.name)] = {"min": float(bits[0]), "max": float(bits[1]), "step": float(bits[2]) if bits.size() > 2 and bits[2].is_valid_float() else 0.0}
	for class_name_key: String in CORE_PROPERTIES:
		if node.is_class(class_name_key):
			for property_name: String in CORE_PROPERTIES[class_name_key]:
				if not wanted.has(property_name): wanted.append(property_name)
	for property_name in wanted: properties[property_name] = to_json_value(node.get(property_name))
	var result := {"path": str(root.get_path_to(node)), "class": node.get_class(), "properties": properties}
	if not ranges.is_empty(): result["ranges"] = ranges
	return result


static func get_selection(root: Node, selected: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if root == null: return result
	for node: Variant in selected:
		if node is Node and (node == root or root.is_ancestor_of(node)): result.append(describe_node(node, root))
	return result


## Compact scene listing: [{path, class}], depth-limited and capped so it stays cheap to prompt with.
static func get_scene_tree(root: Node, max_depth := 6, max_nodes := 80) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if root == null: return result
	_walk(root, root, 0, max_depth, max_nodes, result)
	return result


static func _walk(node: Node, root: Node, depth: int, max_depth: int, max_nodes: int, out: Array[Dictionary]) -> void:
	if out.size() >= max_nodes or depth > max_depth: return
	var entry := {"path": str(root.get_path_to(node)), "class": node.get_class()}
	if node.get_script() != null: entry["script"] = str((node.get_script() as Script).resource_path.get_file())
	out.append(entry)
	for child in node.get_children(): _walk(child, root, depth + 1, max_depth, max_nodes, out)


static func set_property(root: Node, node_path: String, property: String, value: Variant, undo: Object = null) -> Dictionary:
	return set_properties(root, [{"node_path": node_path, "property": property, "value": value}], undo)


## Applies a batch as ONE undo step. Validates everything first; applies nothing if any change is invalid.
static func set_properties(root: Node, batch: Array, undo: Object = null) -> Dictionary:
	if root == null: return {"status": "no_scene"}
	var plan: Array[Dictionary] = []
	for raw: Variant in batch:
		if not raw is Dictionary: return {"status": "invalid_change"}
		var node := find_node(root, str(raw.get("node_path", "")))
		var property := str(raw.get("property", ""))
		if node == null: return {"status": "node_not_found", "node_path": str(raw.get("node_path", ""))}
		if not _has_property(node, property): return {"status": "unknown_property", "node_path": str(root.get_path_to(node)), "property": property}
		var old: Variant = node.get(property)
		if not SIMPLE_TYPES.has(typeof(old)): return {"status": "unsupported_type", "property": property}
		plan.append({"node": node, "property": property, "old": old, "new": coerce(old, raw.get("value"))})
	if plan.is_empty(): return {"status": "empty"}
	if undo != null:
		var label := "OpenUI: set %s" % plan[0].property if plan.size() == 1 else "OpenUI: set %d properties" % plan.size()
		undo.call("create_action", label, UndoRedo.MERGE_DISABLE, root)
		for change in plan:
			undo.call("add_do_property", change.node, change.property, change.new)
			undo.call("add_undo_property", change.node, change.property, change.old)
		undo.call("commit_action")
	else:
		for change in plan: (change.node as Node).set(str(change.property), change.new)
	var applied: Array[Dictionary] = []
	for change in plan:
		applied.append({"node_path": str(root.get_path_to(change.node)), "property": change.property, "value": to_json_value(change.new)})
	return {"status": "ok", "applied": applied}


static func _has_property(node: Node, property: String) -> bool:
	if property.is_empty(): return false
	for entry: Dictionary in node.get_property_list():
		if str(entry.name) == property: return true
	return false


## `select_fn` receives the Node to select; the editor passes a callable wrapping EditorSelection.
static func select(root: Node, node_path: String, select_fn: Callable) -> Dictionary:
	var node := find_node(root, node_path)
	if node == null: return {"status": "node_not_found", "node_path": node_path}
	if select_fn.is_valid(): select_fn.call(node)
	return {"status": "ok", "node_path": str(root.get_path_to(node))}


## Registers the five tools on a session. `host` supplies the editor context (see plugin dock).
static func register(session: OpenUISession, host: Dictionary) -> void:
	var root_fn: Callable = host.root
	var selected_fn: Callable = host.selected
	var undo: Object = host.get("undo")
	var select_fn: Callable = host.get("select", Callable())
	session.register_tool("get_selection", func(_args: Dictionary) -> Variant: return get_selection(root_fn.call(), selected_fn.call()))
	session.register_tool("get_scene_tree", func(args: Dictionary) -> Variant: return get_scene_tree(root_fn.call(), int(args.get("max_depth", 6))))
	session.register_tool("set_property", func(args: Dictionary) -> Variant:
		return set_property(root_fn.call(), str(args.get("node_path", "")), str(args.get("property", "")), args.get("value"), undo))
	session.register_tool("set_properties", func(args: Dictionary) -> Variant:
		var changes: Variant = args.get("changes", [])
		return set_properties(root_fn.call(), changes if changes is Array else [], undo))
	session.register_tool("select", func(args: Dictionary) -> Variant: return select(root_fn.call(), str(args.get("node_path", "")), select_fn))
