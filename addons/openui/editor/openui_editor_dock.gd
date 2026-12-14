@tool
class_name OpenUIEditorDock
extends VBoxContainer

const RECORDING := "res://addons/openui/editor/recordings/tune_enemies.oui"
const SCENE_BAKER := preload("res://addons/openui/editor/openui_scene_baker.gd")
## The "World scene" mode needs the optional addons/openui_world addon; without it the dock is panel-only.
const WORLD_VIEW_PATH := "res://addons/openui_world/openui_world_view.gd"
const WORLD_BAKER_PATH := "res://addons/openui_world/openui_world_baker.gd"
const WORLD_PROMPT := "res://addons/openui/library/world.prompt.txt"
const PERSONA := """## Role: Godot editor tool panels
You build small tool panels that live in the Godot editor's side dock (about 380 px wide, dark theme). The user selects nodes in the scene and asks for a panel to tune them. Be compact: one Title, then one Card per selected node, no chat prose.
The request includes "Editor selection" (real nodes with current property values and ranges) and "Scene tree". Use ONLY node paths and property names from there; use the values as literal defaults and the "ranges" as Slider min/max/step.
Extra component: ColorField($binding, label?) is a color picker; its value is a hex string like "#ff8800". Use it for Color properties. Use Slider for numbers (keep the Slider's min/max inside the property range), Checkbox($binding, label) for booleans, and Input($binding, label, "text") for strings. Do not use ColorField(label, $binding) or named arguments.
Host tools:
Queries: get_selection {} -> [{path, class, properties, ranges}], get_scene_tree {} -> [{path, class, script?}]
Mutations (fire only from a button): set_property {node_path, property, value}, set_properties {changes: [{node_path, property, value}]}, select {node_path}
Panel recipe: declare one $binding per tunable property with the node's current value (e.g. $goblinSpeed = 4), render the control, and give each node an "Apply" Button that runs ONE Mutation: applyGoblin = Mutation("set_properties", {changes: [{node_path: "Goblin", property: "speed", value: $goblinSpeed}, {node_path: "Goblin", property: "tint", value: $goblinTint}]}) with Action([@Run(applyGoblin)]). Add a small Button("Select", Action([@Run(selectGoblin)]), "outline") using the select Mutation. Every Apply is one Ctrl+Z step in the editor. Never use Image or URLs. Any extra Button must use @ToAssistant. Use the exact component names requested (Slider, ColorField, Checkbox, Button). Query and Mutation stay top-level; @Run uses a declared ref, e.g. @Run(applyGoblin), never @Run(applyGoblin))."""
const WORLD_PERSONA := """You build only OpenUI world scenes. Return one concise OpenUI Lang world scene rooted with Area(...). Use only physical world parts (Area, Counter, Shelf, Board, Table, Note, Dice, Enemy, MapTable, ChoiceCard, Item, PriceTag, Say, CoinPile, CameraFocus). Never return panel controls or markdown."""
const WORLD_RECORDINGS := [
	{"match": ["brom", "shop", "weapon", "wares", "sword", "shield", "gold"], "file": "res://examples/tavern_3d/recordings/brom_world_weapons.oui"},
	{"match": ["ambush", "skeleton", "keep", "fight", "enemy", "dice"], "file": "res://examples/adventure/recordings/beat-2.oui"},
	{"match": ["travel", "map", "route", "destination"], "file": "res://examples/adventure/recordings/beat-1.oui"},
	{"match": [], "file": "res://examples/tavern_3d/recordings/brom_world_weapons.oui"},
]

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
var _mode := OptionButton.new()
var _panel_nodes: Array[Control] = []
var _world_mode := VBoxContainer.new()
## "Paste OpenUI Lang" mode: paste an answer, see it render (and stream) in the dock.
var paste_preview := OpenUIPastePreview.new()
var _world_view  # OpenUIWorldView when addons/openui_world is installed, else null
var _world_client := OpenUILLMClient.new()
var _world_session := OpenUISession.new()
var _world_replay: OpenUIReplayTransport
var _world_prompt := LineEdit.new()
var _world_send := Button.new()
var _world_bake := Button.new()
var _world_status := Label.new()
var _world_viewport := SubViewport.new()
var _world_scene_root := Node3D.new()
var _world_busy := false
var _world_context: Array = []
var _world_state := {
	"gold": 120,
	"hp": 72,
	"max_hp": 100,
	"inventory": [{"id": "rusty_dagger", "name": "Rusty Dagger", "icon": "dagger"}],
	"stock": [
		{"id": "iron_sword", "name": "Iron Sword", "price": 60, "stat": "+8 ATK", "icon": "sword", "owned": false},
		{"id": "oak_shield", "name": "Oak Shield", "price": 45, "stat": "+5 DEF", "icon": "shield", "owned": false},
		{"id": "healing_potion", "name": "Healing Potion", "price": 25, "stat": "+40 HP", "icon": "potion", "owned": false},
	],
}


func setup(editor_plugin: EditorPlugin) -> void:
	plugin = editor_plugin


func _ready() -> void:
	custom_minimum_size = Vector2(300, 400)
	add_theme_constant_override("separation", 8)
	var header := HBoxContainer.new()
	var brand := Label.new()
	brand.text = "OpenUI"
	brand.add_theme_font_size_override("font_size", 15)
	brand.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	header.add_child(brand)
	_mode.add_item("Panel tools", 0)
	if ResourceLoader.exists(WORLD_VIEW_PATH):
		_world_view = (load(WORLD_VIEW_PATH) as GDScript).new()
		_mode.add_item("World scene", 1)
	_mode.add_item("Paste OpenUI Lang", 2)
	_mode.item_selected.connect(_on_mode_selected)
	header.add_child(_mode)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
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
	_panel_nodes.append(scroll)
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
	_panel_nodes.append(row)
	var bake_row := HBoxContainer.new()
	bake.text = "Bake to scene..."
	bake.tooltip_text = "Export the current OpenUI render tree as a .tscn with metadata for bindings/actions."
	bake.pressed.connect(_bake_pressed)
	bake_row.add_child(bake)
	keep_live.text = "Keep live"
	keep_live.tooltip_text = "Save an OpenUILiveView with the current program text instead of a static snapshot."
	bake_row.add_child(keep_live)
	add_child(bake_row)
	_panel_nodes.append(bake_row)

	_world_mode.visible = false
	_world_mode.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_world_mode)
	if _world_view != null: _setup_world_preview()
	var world_row := HBoxContainer.new()
	_world_prompt.placeholder_text = "Describe a world scene (shop, ambush, map travel...)"
	_world_prompt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_world_prompt.text_submitted.connect(_submit_world)
	world_row.add_child(_world_prompt)
	_world_send.text = "Generate"
	_world_send.pressed.connect(func() -> void: _submit_world(_world_prompt.text))
	world_row.add_child(_world_send)
	_world_mode.add_child(world_row)
	_world_bake.text = "Bake to scene"
	_world_bake.tooltip_text = "Saves to res://baked/<name>.tscn and opens it in the editor."
	_world_bake.pressed.connect(_bake_world_pressed)
	_world_mode.add_child(_world_bake)
	_world_status.add_theme_font_size_override("font_size", 12)
	_world_mode.add_child(_world_status)
	paste_preview.visible = false
	add_child(paste_preview)

	# Added before current_path is set: on Godot 4.4 setting it focuses the file name field, which must be in the tree.
	add_child(_save_dialog)
	_save_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_save_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.title = "Bake OpenUI Scene"
	_save_dialog.current_path = "res://openui_baked.tscn"
	_save_dialog.add_filter("*.tscn ; Godot Scene")
	_save_dialog.file_selected.connect(_bake_selected)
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

	if _world_view != null: _setup_world_session()
	_apply_editor_colors()
	_load_previews_when_imported()
	if EditorInterface.get_editor_settings() != null:
		EditorInterface.get_editor_settings().settings_changed.connect(_apply_editor_colors)


func _setup_world_session() -> void:
	_world_client.name = "WorldClient"
	add_child(_world_client)
	_world_session.name = "WorldSession"
	_world_session.prompt_path = WORLD_PROMPT
	_world_session.persona = WORLD_PERSONA
	add_child(_world_session)
	_world_session.bind(_world_view, _world_client)
	_register_world_tools()
	_world_session.status_changed.connect(_world_status_changed)
	_world_session.failed.connect(func(message: String) -> void: _set_world_status("error · " + message, true))
	if OS.get_environment("OPENUI_EDITOR_REPLAY") != "1" and OpenUILLMClient.is_configured():
		_set_world_status("live · " + _world_session.model_name())
	else:
		_world_replay = OpenUIReplayTransport.new()
		_world_replay.chunk_size = 24
		_world_client.configuration = {"api_base": "http://replay", "api_key": "replay", "model": "recorded-world"}
		_world_client.set_transport(_world_replay)
		_set_world_status("replay")


func _load_previews_when_imported() -> void:
	var filesystem := EditorInterface.get_resource_filesystem()
	if filesystem != null and filesystem.is_scanning():
		_set_status("importing assets")
		if not filesystem.filesystem_changed.is_connected(_load_previews_when_imported):
			filesystem.filesystem_changed.connect(_load_previews_when_imported)
		return
	if filesystem != null and filesystem.filesystem_changed.is_connected(_load_previews_when_imported):
		filesystem.filesystem_changed.disconnect(_load_previews_when_imported)
	view.set_program(_welcome())
	if _world_view != null: _world_view.set_program(_world_welcome())
	_on_mode_selected(0)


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


func _submit_world(text: String) -> void:
	ask_world(text)


func _status_changed(next: String) -> void:
	_busy = next == "streaming"
	input.editable = not _busy
	bake.disabled = _busy
	_mode.disabled = _busy or _world_busy
	if next == "streaming": _set_status("streaming · " + (session.model_name() if replay == null else "replay"))
	elif next == "idle": _set_status(session.model_name() if replay == null else "replay")


func _world_status_changed(next: String) -> void:
	_world_busy = next == "streaming"
	_world_prompt.editable = not _world_busy
	_world_send.disabled = _world_busy
	_world_bake.disabled = _world_busy
	_mode.disabled = _busy or _world_busy
	if next == "streaming": _set_world_status("streaming · " + (_world_session.model_name() if _world_replay == null else "replay"))
	elif next == "idle": _set_world_status("ready · " + (_world_session.model_name() if _world_replay == null else "replay"))


func _set_status(text: String, error := false) -> void:
	status.text = text
	status.add_theme_color_override("font_color", Color("e0827d") if error else Color("8fd3ef"))


func _set_world_status(text: String, error := false) -> void:
	_world_status.text = text
	_world_status.add_theme_color_override("font_color", Color("e0827d") if error else Color("8fd3ef"))


func _welcome() -> String:
	return """root = Col([eyebrow, body], 2)
eyebrow = Badge("EDITOR TOOL PANELS", "info")
body = Text("Select nodes in the scene, then describe a panel: sliders, toggles and color pickers that edit them with undo.", "sm", "muted")"""


func _world_welcome() -> String:
	return """root = Area([focus, table, counter, speech])
focus = CameraFocus("table", 1.0)
table = Table([map], "table")
map = MapTable([{id: "tavern", name: "Tavern", x: 0, y: 0, kind: "city"}, {id: "keep", name: "Old Keep", x: 1, y: 0.35, kind: "tower"}], [["tavern", "keep"]], "tavern", {}, "table")
counter = Counter([item, coins], "counter")
item = Item("Iron Sword", "sword", 60, "+8 ATK", {}, false, "counter")
coins = CoinPile(120, "purse")
speech = Say("Storyteller", "Describe a world scene to replace this preview.", "storyteller")"""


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


func ask_world(prompt: String) -> bool:
	var text := prompt.strip_edges()
	if text.is_empty() or _world_busy or _world_view == null:
		return false
	_world_prompt.clear()
	if _world_replay != null:
		var replay_path := _pick_world_recording(text)
		_world_replay.program = FileAccess.get_file_as_string(replay_path)
	return _world_session.ask(text)


func _setup_world_preview() -> void:
	var preview := SubViewportContainer.new()
	preview.custom_minimum_size = Vector2(0, 220)
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.stretch = true
	_world_mode.add_child(preview)
	_world_viewport.disable_3d = false
	_world_viewport.own_world_3d = true  # otherwise the preview leaks into the edited scene's 3D viewport
	_world_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_world_viewport.size = Vector2i(960, 540)
	preview.add_child(_world_viewport)
	preview.resized.connect(func() -> void:
		_world_viewport.size = Vector2i(maxi(64, int(preview.size.x)), maxi(64, int(preview.size.y))))
	_world_viewport.add_child(_world_scene_root)
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("121722")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("7080a3")
	environment.ambient_light_energy = 0.9
	env.environment = environment
	_world_scene_root.add_child(env)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.2
	key.light_color = Color("ffe3b8")
	key.rotation_degrees = Vector3(-55, 35, 0)
	_world_scene_root.add_child(key)
	var fill := OmniLight3D.new()
	fill.light_energy = 0.8
	fill.light_color = Color("8cb3ff")
	fill.position = Vector3(0.8, 1.2, 1.2)
	_world_scene_root.add_child(fill)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4.0, 4.0)
	floor.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("2b3040")
	floor_mat.roughness = 0.96
	floor.material_override = floor_mat
	_world_scene_root.add_child(floor)
	_world_context = [floor, key, fill]
	var table_top := MeshInstance3D.new()
	var table_mesh := BoxMesh.new()
	table_mesh.size = Vector3(2.2, 0.06, 1.0)
	table_top.mesh = table_mesh
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("5a4636")
	wood.roughness = 0.85
	table_top.material_override = wood
	table_top.name = "TableTop"
	table_top.position = Vector3(-0.1, -0.01, 0.35)
	_world_scene_root.add_child(table_top)
	_world_context.append(table_top)
	var camera := Camera3D.new()
	camera.look_at_from_position(Vector3(0.0, 1.35, 2.55), Vector3(0, 0.55, 0), Vector3.UP)
	camera.current = true
	_world_scene_root.add_child(camera)
	_world_view.interaction_enabled = false
	_world_scene_root.add_child(_world_view)
	_add_world_anchor("table", Vector3(-0.25, 0.02, 0.2))
	_add_world_anchor("counter", Vector3(0.0, 0.02, 0.55))
	_add_world_anchor("shelf", Vector3(1.1, 0.02, -0.55))
	_add_world_anchor("board", Vector3(-1.1, 0.95, -0.75))
	_add_world_anchor("card_row", Vector3(-0.25, 0.02, 1.15))
	_add_world_anchor("dice_tray", Vector3(0.95, 0.02, 0.65))
	_add_world_anchor("enemy_floor", Vector3(0.8, 0.02, -0.9))
	_add_world_anchor("loot_spot", Vector3(-0.6, 0.02, 0.85))
	_add_world_anchor("purse", Vector3(0.72, 0.02, 0.95))
	_add_world_anchor("storyteller", Vector3(0.0, 0.0, -1.1))
	_add_world_anchor("hand", Vector3(1.5, 1.2, 1.2))
	_add_world_anchor("scenery", Vector3(0.0, 0.02, 0.0)).scale = Vector3.ONE * 0.5


func _add_world_anchor(name: String, at: Vector3) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = "PreviewAnchor_" + name
	marker.position = at
	_world_scene_root.add_child(marker)
	_world_view.register_anchor(name, marker)
	return marker


func _register_world_tools() -> void:
	_world_session.register_tool("get_player", func(_args: Dictionary) -> Variant:
		return {
			"gold": int(_world_state.gold),
			"hp": int(_world_state.hp),
			"max_hp": int(_world_state.max_hp),
			"inventory": (_world_state.inventory as Array).duplicate(true),
		})
	_world_session.register_tool("get_shop_stock", func(_args: Dictionary) -> Variant:
		return (_world_state.stock as Array).duplicate(true))
	_world_session.register_tool("buy_item", func(args: Dictionary) -> Variant:
		var item_id := str(args.get("item_id", ""))
		for item in _world_state.stock:
			if str(item.id) != item_id:
				continue
			if bool(item.owned):
				return {"status": "already_owned", "gold": _world_state.gold}
			item.owned = true
			_world_state.gold = maxi(0, int(_world_state.gold) - int(item.price))
			(_world_state.inventory as Array).append({"id": item.id, "name": item.name, "icon": item.icon})
			return {"status": "ok", "gold": _world_state.gold}
		return {"status": "unknown_item"})


func _pick_world_recording(prompt: String) -> String:
	var text := prompt.to_lower()
	for candidate in WORLD_RECORDINGS:
		var words: Array = candidate.get("match", [])
		if words.is_empty():
			return str(candidate.file)
		for word in words:
			if text.contains(str(word).to_lower()):
				return str(candidate.file)
	return str(WORLD_RECORDINGS[-1].file)


func _bake_world_pressed() -> void:
	if _world_view == null or _world_view.rendered_node_count() <= 0:
		_set_world_status("nothing to bake", true)
		return
	var name_seed := _world_prompt.text if not _world_prompt.text.strip_edges().is_empty() else "world_scene"
	var result: Dictionary = load(WORLD_BAKER_PATH).save_view(_world_view, _scene_name(name_seed), _world_context)
	if result.status != "ok":
		_set_world_status("bake failed · %s" % result.status, true)
		return
	EditorInterface.open_scene_from_path(str(result.path))
	_set_world_status("baked scene · " + str(result.path))


func bake_current_world_view() -> void:
	_bake_world_pressed()


func _scene_name(text: String) -> String:
	var slug := text.strip_edges().to_snake_case()
	if slug.is_empty():
		slug = "world_scene"
	return slug.substr(0, 48)


func _on_mode_selected(index: int) -> void:
	var id := _mode.get_item_id(index)
	for node in _panel_nodes:
		node.visible = id == 0
	_world_mode.visible = id == 1
	paste_preview.visible = id == 2
