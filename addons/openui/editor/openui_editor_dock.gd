@tool
class_name OpenUIEditorDock
extends VBoxContainer

const RECORDING := "res://addons/openui/editor/recordings/tune_enemies.oui"
const SCENE_BAKER := preload("res://addons/openui/editor/openui_scene_baker.gd")
const PERSONA := """## Role: Godot editor tool panels
You build small tool panels that live in the Godot editor's side dock (about 380 px wide, dark theme). The user selects nodes in the scene and asks for a panel to tune them. Be compact: one Title, then one Card per selected node, no chat prose.
The request includes "Editor selection" (real nodes with current property values and ranges) and "Scene tree". Use ONLY node paths and property names from there; use the values as literal defaults and the "ranges" as Slider min/max/step.
Extra component: ColorField($binding, label?) is a color picker; its value is a hex string like "#ff8800". Use it for Color properties. Use Slider for numbers (keep the Slider's min/max inside the property range), Checkbox($binding, label) for booleans, and Input($binding, label, "text") for strings. Do not use ColorField(label, $binding) or named arguments.
Host tools:
Queries: get_selection {} -> [{path, class, properties, ranges}], get_scene_tree {} -> [{path, class, script?}]
Mutations (fire only from a button): set_property {node_path, property, value}, set_properties {changes: [{node_path, property, value}]}, select {node_path}
Panel recipe: declare one $binding per tunable property with the node's current value (e.g. $goblinSpeed = 4), render the control, and give each node an "Apply" Button that runs ONE Mutation: applyGoblin = Mutation("set_properties", {changes: [{node_path: "Goblin", property: "speed", value: $goblinSpeed}, {node_path: "Goblin", property: "tint", value: $goblinTint}]}) with Action([@Run(applyGoblin)]). Add a small Button("Select", Action([@Run(selectGoblin)]), "outline") using the select Mutation. Every Apply is one Ctrl+Z step in the editor. Never use Image or URLs. Any extra Button must use @ToAssistant. Use the exact component names requested (Slider, ColorField, Checkbox, Button). Query and Mutation stay top-level; @Run uses a declared ref, e.g. @Run(applyGoblin), never @Run(applyGoblin))."""

var plugin: EditorPlugin
var view := OpenUIView.new()
var client := OpenUILLMClient.new()
var session := OpenUISession.new()
var input := LineEdit.new()
var send := Button.new()
var bake := Button.new()
var keep_live := CheckButton.new()
var status := Label.new()
var _save_dialog := EditorFileDialog.new()
var replay: OpenUIReplayTransport
var _pill := PanelContainer.new()
var _canvas := PanelContainer.new()
var _busy := false


func setup(editor_plugin: EditorPlugin) -> void:
	plugin = editor_plugin


func _ready() -> void:
	custom_minimum_size = Vector2(300, 400)
	add_theme_constant_override("separation", 8)
	var header := HBoxContainer.new()
	var brand := Label.new()
	brand.text = "OpenUI"
	brand.add_theme_font_size_override("font_size", 15)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(brand)
	status.add_theme_font_size_override("font_size", 12)
	_pill.add_child(status)
	header.add_child(_pill)
	add_child(header)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(_canvas)
	add_child(scroll)
	view.library = OpenUIEditorTools.make_registry()
	view.theme_preset = "default_dark"
	view.reveal_pacing = false
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.add_child(view)
	var row := HBoxContainer.new()
	input.placeholder_text = "e.g. make a panel to tune these enemies' speed and HP"
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.text_submitted.connect(_submit)
	row.add_child(input)
	send.text = "Send"
	send.pressed.connect(func() -> void: _submit(input.text))
	row.add_child(send)
	add_child(row)
	var bake_row := HBoxContainer.new()
	bake.text = "Bake to scene..."
	bake.tooltip_text = "Export the current OpenUI render tree as a .tscn with metadata for bindings/actions."
	bake.pressed.connect(_bake_pressed)
	bake_row.add_child(bake)
	keep_live.text = "Keep live"
	keep_live.tooltip_text = "Save an OpenUILiveView with the current program text instead of a static snapshot."
	bake_row.add_child(keep_live)
	add_child(bake_row)
	_save_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_save_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.title = "Bake OpenUI Scene"
	_save_dialog.current_path = "res://openui_baked.tscn"
	_save_dialog.add_filter("*.tscn ; Godot Scene")
	_save_dialog.file_selected.connect(_bake_selected)
	add_child(_save_dialog)
	client.name = "Client"
	add_child(client)
	session.name = "Session"
	session.persona = PERSONA
	add_child(session)
	session.bind(view, client)
	session.status_changed.connect(_status_changed)
	session.failed.connect(func(message: String) -> void: _set_status("error · " + message, true))
	var host := {
		"root": func() -> Node: return EditorInterface.get_edited_scene_root(),
		"selected": func() -> Array: return EditorInterface.get_selection().get_selected_nodes(),
		"select": func(node: Node) -> void:
			var selection := EditorInterface.get_selection()
			selection.clear()
			selection.add_node(node),
	}
	if plugin != null: host["undo"] = plugin.get_undo_redo()
	OpenUIEditorTools.register(session, host)
	if OS.get_environment("OPENUI_EDITOR_REPLAY") != "1" and OpenUILLMClient.is_configured():
		_set_status(session.model_name())
	else:
		replay = OpenUIReplayTransport.new()
		replay.chunk_size = 40
		client.configuration = {"api_base": "http://replay", "api_key": "replay", "model": "recorded"}
		client.set_transport(replay)
		_set_status("replay")
	_apply_editor_colors()
	view.set_program(_welcome())
	if EditorInterface.get_editor_settings() != null:
		EditorInterface.get_editor_settings().settings_changed.connect(_apply_editor_colors)


func ask(prompt: String) -> bool:
	var text := prompt.strip_edges()
	if text.is_empty() or _busy: return false
	if replay != null: replay.program = FileAccess.get_file_as_string(RECORDING)
	var root := EditorInterface.get_edited_scene_root()
	var context := {
		"Editor selection": OpenUIEditorTools.get_selection(root, EditorInterface.get_selection().get_selected_nodes()),
		"Scene tree": OpenUIEditorTools.get_scene_tree(root),
	}
	input.clear()
	return session.ask(text, context)


func _submit(text: String) -> void:
	ask(text)


func _status_changed(next: String) -> void:
	_busy = next == "streaming"
	input.editable = not _busy
	bake.disabled = _busy
	if next == "streaming": _set_status("streaming · " + (session.model_name() if replay == null else "replay"))
	elif next == "idle": _set_status(session.model_name() if replay == null else "replay")


func _set_status(text: String, error := false) -> void:
	status.text = text
	status.add_theme_color_override("font_color", Color("e0827d") if error else Color("8fd3ef"))


func _welcome() -> String:
	return """root = Col([eyebrow, body], 2)
eyebrow = Badge("EDITOR TOOL PANELS", "info")
body = Text("Select nodes in the scene, then describe a panel: sliders, toggles and color pickers that edit them with undo.", "sm", "muted")"""


func _apply_editor_colors() -> void:
	var base := Color("2b2f36")
	var settings := EditorInterface.get_editor_settings()
	if settings != null and settings.has_setting("interface/theme/base_color"): base = settings.get_setting("interface/theme/base_color")
	var box := StyleBoxFlat.new()
	box.bg_color = base.darkened(0.15)
	box.border_color = base.lightened(0.15)
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(10)
	_canvas.add_theme_stylebox_override("panel", box)
	var pill := StyleBoxFlat.new()
	pill.bg_color = base.lightened(0.08)
	pill.set_corner_radius_all(99)
	pill.content_margin_left = 10
	pill.content_margin_right = 10
	pill.content_margin_top = 2
	pill.content_margin_bottom = 2
	_pill.add_theme_stylebox_override("panel", pill)
	var theme_base := OpenUITheme.default_dark()
	theme_base.background = base.darkened(0.15)
	view.library.ui_theme = theme_base
	view.theme = theme_base.build()


func _bake_pressed() -> void:
	if view.rendered_node_count() <= 0:
		_set_status("nothing to bake", true)
		return
	_save_dialog.popup_centered_ratio(0.6)


func _bake_selected(path: String) -> void:
	var output_path := path
	if not output_path.ends_with(".tscn"): output_path += ".tscn"
	var result := SCENE_BAKER.save_view_to_path(view, output_path, keep_live.button_pressed)
	if result.status == "ok":
		_set_status(("baked live scene · " if keep_live.button_pressed else "baked scene · ") + output_path)
	else:
		_set_status("bake failed · %s" % result.status, true)
