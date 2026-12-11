class_name OpenUIComponentRegistry
extends Resource

const LIBRARIES := {
	"intelligent_ui": "res://addons/openui/library/intelligent_ui.spec.json",
	"default": "res://addons/openui/library/default.spec.json",
	"game": "res://addons/openui/library/game.spec.json",
}

var spec: Dictionary = {}
var functions: Dictionary = {}
var ui_theme := OpenUITheme.new()
## True for OpenUI's default (react-ui) library. Its Card, Col, Text, Button, Input, Select, Table, ...
## have other signatures than the Intelligent UI components of the same name, so they get their own
## renderers (OpenUIDefaultComponents) first.
var default_library := false


func _init(library_spec: Dictionary = {}) -> void:
	spec = library_spec
	functions = OpenUIFunctions.all()
	default_library = str(spec.get("id", "")) == "openui-default"


static func from_file(path: String) -> OpenUIComponentRegistry:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return OpenUIComponentRegistry.new(parsed if parsed is Dictionary else {})


## A bundled library by name: "intelligent_ui" (also for ""), "default" or "game".
static func named(library_name: String) -> OpenUIComponentRegistry:
	return from_file(LIBRARIES.get(library_name, LIBRARIES.intelligent_ui))


func has_renderer(type_name: String) -> bool:
	if default_library and OpenUIDefaultComponents.supports(type_name): return true
	return OpenUILayoutComponents.supports(type_name) or OpenUITextComponents.supports(type_name) or OpenUIRichTextComponents.supports(type_name) or OpenUIInputComponents.supports(type_name) or OpenUIAdvancedInputComponents.supports(type_name) or OpenUIMediaComponents.supports(type_name) or OpenUIPlayComponents.supports(type_name) or OpenUISvgComponents.supports(type_name) or OpenUIGameComponents.supports(type_name) or OpenUIGameKit.supports(type_name) or type_name == "SelectItem"


func create_component(type_name: String) -> Control:
	if default_library and OpenUIDefaultComponents.supports(type_name): return OpenUIDefaultComponents.create(type_name)
	if OpenUILayoutComponents.supports(type_name): return OpenUILayoutComponents.create(type_name)
	if OpenUITextComponents.supports(type_name): return OpenUITextComponents.create(type_name)
	if OpenUIRichTextComponents.supports(type_name): return OpenUIRichTextComponents.create(type_name)
	if OpenUIInputComponents.supports(type_name): return OpenUIInputComponents.create(type_name)
	if OpenUIAdvancedInputComponents.supports(type_name): return OpenUIAdvancedInputComponents.create(type_name)
	if OpenUIMediaComponents.supports(type_name): return OpenUIMediaComponents.create(type_name)
	if OpenUIPlayComponents.supports(type_name): return OpenUIPlayComponents.create(type_name)
	if OpenUISvgComponents.supports(type_name): return OpenUISvgComponents.create(type_name)
	if OpenUIGameComponents.supports(type_name): return OpenUIGameComponents.create(type_name)
	if OpenUIGameKit.supports(type_name): return OpenUIGameKit.create(type_name)
	if type_name == "SelectItem": return Label.new()
	var placeholder := Label.new()
	placeholder.text = "Unsupported OpenUI component: " + type_name
	placeholder.add_theme_color_override("font_color", ui_theme.danger)
	return placeholder


func update_component(control: Control, type_name: String, props: Dictionary) -> void:
	if default_library and OpenUIDefaultComponents.supports(type_name): OpenUIDefaultComponents.update(control, type_name, props, ui_theme)
	elif OpenUILayoutComponents.supports(type_name): OpenUILayoutComponents.update(control, type_name, props, ui_theme)
	elif OpenUITextComponents.supports(type_name): OpenUITextComponents.update(control, type_name, props, ui_theme)
	elif OpenUIRichTextComponents.supports(type_name): OpenUIRichTextComponents.update(control, type_name, props, ui_theme)
	elif OpenUIInputComponents.supports(type_name): OpenUIInputComponents.update(control, type_name, props, ui_theme)
	elif OpenUIAdvancedInputComponents.supports(type_name): OpenUIAdvancedInputComponents.update(control, type_name, props, ui_theme)
	elif OpenUIMediaComponents.supports(type_name): OpenUIMediaComponents.update(control, type_name, props, ui_theme)
	elif OpenUIPlayComponents.supports(type_name): OpenUIPlayComponents.update(control, type_name, props, ui_theme)
	elif OpenUISvgComponents.supports(type_name): OpenUISvgComponents.update(control, type_name, props, ui_theme)
	elif OpenUIGameComponents.supports(type_name): OpenUIGameComponents.update(control, type_name, props, ui_theme)
	elif OpenUIGameKit.supports(type_name): OpenUIGameKit.update(control, type_name, props, ui_theme)
	elif type_name == "SelectItem": (control as Label).text = str(props.get("label", props.get("value", "")))


func content_host(control: Control, type_name: String) -> Control:
	if default_library and OpenUIDefaultComponents.supports(type_name): return OpenUIDefaultComponents.content(control, type_name)
	if OpenUILayoutComponents.supports(type_name): return OpenUILayoutComponents.content(control, type_name)
	if OpenUIAdvancedInputComponents.supports(type_name): return OpenUIAdvancedInputComponents.content(control, type_name)
	if OpenUIPlayComponents.supports(type_name): return OpenUIPlayComponents.content(control, type_name)
	return control


## True when type_name places its children by prop path (see slot_host).
func routes_slots(type_name: String) -> bool:
	return default_library and OpenUIDefaultComponents.routes_slots(type_name)


## The Control that receives the child found at relative prop path `slot` ("buttons", "fields/0",
## "footer/price", "children/2/0", ...); `fallback` is the component's content host.
func slot_host(control: Control, type_name: String, slot: String, fallback: Control) -> Control:
	var host := OpenUIDefaultComponents.slot_host(control, type_name, slot) if default_library else null
	return host if host != null else fallback


func action_param_names(action_name: String) -> Array[String]:
	var result: Array[String] = []
	var action: Dictionary = spec.get("schema", {}).get("actions", {}).get(action_name, {})
	for name in action.get("params", {}).get("properties", {}): result.append(str(name))
	return result
