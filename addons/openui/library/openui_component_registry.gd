class_name OpenUIComponentRegistry
extends Resource

var spec: Dictionary = {}
var functions: Dictionary = {}
var ui_theme := OpenUITheme.new()


func _init(library_spec: Dictionary = {}) -> void:
	spec = library_spec
	functions = {"Upper": _upper, "Join": _join, "Format": _format}


static func from_file(path: String) -> OpenUIComponentRegistry:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return OpenUIComponentRegistry.new(parsed if parsed is Dictionary else {})


func has_renderer(type_name: String) -> bool:
	if OpenUILayoutComponents.supports(type_name) or OpenUITextComponents.supports(type_name) or OpenUIInputComponents.supports(type_name): return true
	return ["SelectItem", "Table"].has(type_name)


func create_component(type_name: String) -> Control:
	if OpenUILayoutComponents.supports(type_name): return OpenUILayoutComponents.create(type_name)
	if OpenUITextComponents.supports(type_name): return OpenUITextComponents.create(type_name)
	if OpenUIInputComponents.supports(type_name): return OpenUIInputComponents.create(type_name)
	if type_name == "SelectItem": return Label.new()
	if type_name == "Table": return VBoxContainer.new()
	var placeholder := Label.new()
	placeholder.text = "Unsupported OpenUI component: " + type_name
	placeholder.add_theme_color_override("font_color", ui_theme.danger)
	return placeholder


func update_component(control: Control, type_name: String, props: Dictionary) -> void:
	if OpenUILayoutComponents.supports(type_name): OpenUILayoutComponents.update(control, type_name, props, ui_theme)
	elif OpenUITextComponents.supports(type_name): OpenUITextComponents.update(control, type_name, props, ui_theme)
	elif OpenUIInputComponents.supports(type_name): OpenUIInputComponents.update(control, type_name, props, ui_theme)
	elif type_name == "SelectItem": (control as Label).text = str(props.get("label", props.get("value", "")))


func content_host(control: Control, type_name: String) -> Control:
	if OpenUILayoutComponents.supports(type_name): return OpenUILayoutComponents.content(control, type_name)
	return control


func action_param_names(action_name: String) -> Array[String]:
	var result: Array[String] = []
	var action: Dictionary = spec.get("schema", {}).get("actions", {}).get(action_name, {})
	for name in action.get("params", {}).get("properties", {}): result.append(str(name))
	return result


func _upper(args: Dictionary) -> String:
	return str(args.get("text", "")).to_upper()


func _join(args: Dictionary) -> String:
	var values: Array[String] = []
	var field := str(args.get("field", ""))
	for item in args.get("list", []):
		if item == null: continue
		values.append(str(item.get(field, "")) if item is Dictionary and not field.is_empty() else str(item))
	return str(args.get("sep", ", ")).join(values)


func _format(args: Dictionary) -> String:
	var value := float(args.get("value", 0))
	var decimals := int(args.get("decimals", 0 if value == floor(value) else 1))
	var text := String.num(value, decimals)
	if str(args.get("kind", "number")) == "percent": return text + "%"
	if str(args.get("kind", "number")) == "currency": return str(args.get("currency", "$")) + text
	return text
