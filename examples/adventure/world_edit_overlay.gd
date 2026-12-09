class_name AdventureWorldEditOverlay
extends CanvasLayer

const FONT := "res://assets/fonts/im_fell_english/IMFellEnglish-Regular.ttf"
const PANEL_WIDTH := 300.0
const PATCH_REPLIES := [
	{"match": ["ashbone", "strong", "stronger", "harder", "buff"], "file": "res://examples/adventure/recordings/edit_patch_ashbone.oui"},
	{"match": ["golden", "sword", "relic", "gold"], "file": "res://examples/adventure/recordings/edit_patch_golden_sword.oui"},
]

var scene
var world_view
var gm

var _panel := PanelContainer.new()
var _column := VBoxContainer.new()
var _inspector := OpenUIView.new()
var _ask_row := HBoxContainer.new()
var _ask_input := LineEdit.new()
var _ask_send := Button.new()
var _hint := Label.new()
var _duplicate := Button.new()
var _delete := Button.new()

var _target: Node3D
var _bindings: Dictionary = {}
var _last_state: Dictionary = {}
var _open := false
var _theme: Theme


func setup(host) -> void:
	scene = host
	world_view = host.view
	gm = host.gm
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	set_process(true)
	set_process_unhandled_input(true)


func _build_ui() -> void:
	add_child(_panel)
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	# Parchment card in the game's own look: IM Fell type, same inks as the world Note / PriceTag.
	var palette := OpenUITheme.tavern_board()
	palette.text_scale = 1.0
	palette.faint = Color("7a5a2c")
	palette.gap = 3
	palette.writes_in = false
	_theme = palette.build()
	_theme.set_font("font", "Label", load(FONT))
	_panel.theme = _theme
	var style := StyleBoxFlat.new()
	style.bg_color = Color("e9d8b0")
	style.border_color = Color("6b4a22")
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(12)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 10
	style.shadow_offset = Vector2(3, 5)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.add_child(_column)
	_column.add_theme_constant_override("separation", 6)
	_inspector.reveal_pacing = false
	_inspector.animate_changes = false
	_inspector.theme_preset = "tavern_board"
	_inspector.custom_minimum_size = Vector2(PANEL_WIDTH, 60)
	_column.add_child(_inspector)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	_duplicate.text = "Duplicate"
	_duplicate.pressed.connect(_duplicate_target)
	actions.add_child(_duplicate)
	_delete.text = "Delete"
	_delete.pressed.connect(_delete_target)
	actions.add_child(_delete)
	_column.add_child(actions)
	_inspector.library.ui_theme = palette  # compact scale; the preset above only seeds the registry
	_inspector.theme = _theme
	_column.add_child(HSeparator.new())
	_ask_input.placeholder_text = "Ask: make Ashbone stronger"
	_ask_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ask_input.custom_minimum_size = Vector2(0, 30)
	_ask_input.text_submitted.connect(func(_text: String) -> void: _submit_ask())
	_ask_row.add_theme_constant_override("separation", 6)
	_ask_row.add_child(_ask_input)
	_ask_send.text = "Ask"
	_ask_send.pressed.connect(_submit_ask)
	_ask_row.add_child(_ask_send)
	_column.add_child(_ask_row)
	_hint.add_theme_font_override("font", load(FONT) as Font)
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_color_override("font_color", Color("6b5338"))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_hint.text = "Tab or right-click: inspect looked-at part. Esc: close"
	_column.add_child(_hint)


## The OpenUIView has no intrinsic height, so size it to its content and shrink the card around it.
func _fit_panel() -> void:
	var content := _inspector.get_node_or_null("OpenUIContent") as Control
	if content == null:
		return
	var wanted := ceilf(content.get_combined_minimum_size().y)
	if absf(wanted - _inspector.custom_minimum_size.y) > 0.5:
		_inspector.custom_minimum_size = Vector2(PANEL_WIDTH, wanted)
		_panel.reset_size()


func _process(_delta: float) -> void:
	if not _open or not is_instance_valid(_target):
		return
	_fit_panel()
	_position_panel()
	_apply_live_edits()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and _open:
		close_inspector()
		get_viewport().set_input_as_handled()
		return
	var toggle := false
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		toggle = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		toggle = true
	if not toggle:
		return
	if _open:
		close_inspector()
	else:
		open_focused()
	get_viewport().set_input_as_handled()


func open_focused() -> void:
	var part: Node3D = _focused_part()
	if part == null:
		_set_hint("No world part in focus.")
		return
	_open_for(part)


func close_inspector() -> void:
	_open = false
	_target = null
	_panel.visible = false


func _duplicate_target() -> void:
	if _target == null: return
	var result: Dictionary = world_view.duplicate_part(str(_target.get_meta("openui_statement_id", "")))
	_set_hint("Duplicated %s" % str(result.get("id", "part")) if str(result.get("status", "")) == "ok" else "Could not duplicate part")


func _delete_target() -> void:
	if _target == null: return
	var id := str(_target.get_meta("openui_statement_id", ""))
	var result: Dictionary = world_view.delete_part(id)
	if str(result.get("status", "")) == "ok": close_inspector()
	else: _set_hint("Could not delete part")


func _open_for(part: Node3D) -> void:
	var fields := _editable_fields(part)
	if fields.is_empty():
		_set_hint("Selected part has no editable exports.")
		return
	_target = part
	_bindings.clear()
	var lines: Array[String] = []
	var field_ids: Array[String] = []
	for field in fields:
		var binding := "$" + str(field.name)
		_bindings[binding] = field
		lines.append("%s = %s" % [binding, _literal(part.get(str(field.name)))])
		var statement := "field_" + str(field.name).to_snake_case().validate_node_name()
		field_ids.append(statement)
		if not (field.enum_values as Array).is_empty():
			lines.append("%s = Select(%s, %s, \"%s\")" % [statement, binding, _literal(field.enum_values), str(field.label)])
		elif int(field.type) == TYPE_INT:
			lines.append("%s = Slider(%s, %d, %d, %d, \"%s\")" % [statement, binding, int(field.min), int(field.max), int(field.step), str(field.label)])
		elif int(field.type) == TYPE_FLOAT:
			lines.append("%s = Slider(%s, %s, %s, %s, \"%s\")" % [statement, binding, str(field.min), str(field.max), str(field.step), str(field.label)])
		elif int(field.type) == TYPE_BOOL:
			lines.append("%s = Checkbox(%s, \"%s\")" % [statement, binding, _escape(str(field.label))])
		else:
			lines.append("%s = Input(%s, \"%s\")" % [statement, binding, _escape(str(field.label))])
	var title := "Edit %s" % str(part.get_meta("openui_type", part.name))
	lines.append("title = Title(\"%s\", \"md\")" % _escape(title))
	lines.append("root = Col([title, %s], 1)" % ",".join(field_ids))
	_inspector.custom_minimum_size = Vector2(PANEL_WIDTH, 60)
	_inspector.reset()  # set_program keeps old $state otherwise, so re-opening would show stale values
	_inspector.set_program("\n".join(lines))
	_last_state = _inspector.state_snapshot()
	_open = true
	_panel.visible = true
	_position_panel()
	_ask_input.clear()
	_set_hint("Editing " + str(part.get_meta("openui_statement_id", part.name)))


func _focused_part() -> Node3D:
	if world_view == null or world_view.interactor == null:
		return null
	return world_view.interactor.focused_part()


func _position_panel() -> void:
	var camera: Camera3D = scene.camera as Camera3D
	if camera == null or _target == null:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var anchor := _target.global_position + Vector3(0, 0.8, 0)
	var screen: Vector2 = camera.unproject_position(anchor)
	var size := _panel.size
	# Beside the object, on whichever side has room, so the card never covers what it edits.
	var left := screen.x - 90.0 - size.x
	var x := clampf(left if left >= 8.0 else screen.x + 90.0, 8.0, viewport_size.x - size.x - 8.0)
	var y := clampf(screen.y - size.y * 0.5, 8.0, viewport_size.y - size.y - 8.0)
	_panel.position = Vector2(x, maxf(y, 120.0) if x < 420.0 else y)  # keep clear of the HUD title top-left


func _editable_fields(part: Node3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in part.get_property_list():
		var usage := int(entry.usage)
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		if usage & PROPERTY_USAGE_EDITOR == 0:
			continue
		var prop_type := int(entry.type)
		if prop_type not in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL, TYPE_STRING]:
			continue
		if prop_type == TYPE_STRING and int(entry.hint) in [PROPERTY_HINT_FILE, PROPERTY_HINT_GLOBAL_FILE]:
			continue
		var info := {
			"name": str(entry.name),
			"label": _human_label(str(entry.name)),
			"type": prop_type,
			"min": 0.0,
			"max": 100.0,
			"step": 1.0,
			"enum_values": [],
		}
		if int(entry.hint) == PROPERTY_HINT_RANGE:
			var bits := str(entry.hint_string).split(",")
			if bits.size() >= 2:
				info.min = float(bits[0])
				info.max = float(bits[1])
				info.step = float(bits[2]) if bits.size() > 2 and bits[2].is_valid_float() else 1.0
		elif int(entry.hint) == PROPERTY_HINT_ENUM:
			var options: Array[String] = []
			for raw in str(entry.hint_string).split(","):
				var clean := raw.strip_edges()
				if not clean.is_empty():
					options.append(clean)
			info.enum_values = options
		elif prop_type == TYPE_INT:
			var current := int(part.get(info.name))
			info.min = mini(0, current)
			info.max = maxi(30, current + 10)  # stable range so the thumb visibly moves when the value changes
			info.step = 1.0
		elif prop_type == TYPE_FLOAT:
			var current_f := float(part.get(info.name))
			info.min = minf(0.5, current_f)
			info.max = maxf(3.0, current_f + 0.5)
			info.step = 0.05
		out.append(info)
	return out


func _human_label(name: String) -> String:
	var labels := {"title": "Name", "scale_amount": "Size", "max_hp": "Maximum HP", "hp": "Current HP", "tint": "Colour", "model": "Model / Variant", "owned": "Owned", "desc": "Description", "action": "Interaction"}
	return str(labels.get(name, name.replace("_", " ").capitalize()))


func _apply_live_edits() -> void:
	var state := _inspector.state_snapshot()
	for binding in _bindings.keys():
		if not state.has(binding):
			continue
		var value: Variant = state[binding]
		if _last_state.has(binding) and _same(_last_state[binding], value):
			continue
		_apply_binding(binding, value)
	_last_state = state.duplicate(true)


func _apply_binding(binding: String, value: Variant) -> void:
	if _target == null or not _bindings.has(binding):
		return
	var field: Dictionary = _bindings[binding]
	var name := str(field.name)
	var current: Variant = _target.get(name)
	var next: Variant = _coerce_value(current, value)
	var change_name := name
	if name == "title": change_name = "name"
	elif name == "scale_amount": change_name = "size"
	elif name == "tint": change_name = "colour"
	if world_view != null:
		world_view.edit_part(str(_target.get_meta("openui_statement_id", "")), {change_name: next})
	else:
		_target.set(name, next)


func _coerce_value(current: Variant, value: Variant) -> Variant:
	match typeof(current):
		TYPE_INT:
			return int(roundf(float(value))) if (value is int or value is float or str(value).is_valid_float()) else current
		TYPE_FLOAT:
			return float(value) if (value is int or value is float or str(value).is_valid_float()) else current
		TYPE_BOOL:
			if value is String:
				return str(value).to_lower() in ["1", "true", "yes", "on"]
			return bool(value)
		TYPE_STRING:
			return str(value)
	return value


func _submit_ask() -> void:
	if _target == null:
		return
	var request := _ask_input.text.strip_edges()
	if request.is_empty():
		return
	var statement_id := str(_target.get_meta("openui_statement_id", ""))
	if statement_id.is_empty():
		_set_hint("Part has no statement id.")
		return
	var prompt := "edit %s: %s" % [statement_id, request]
	_ask_input.clear()
	if gm != null and gm.is_replay():
		var patch_path := _pick_patch(request)
		if patch_path.is_empty():
			_set_hint("No replay patch for that request.")
			return
		world_view.apply_patch(FileAccess.get_file_as_string(patch_path))
		_set_hint("Applied replay patch.")
		call_deferred("_reopen_statement", statement_id)
		return
	if gm == null:
		_set_hint("No active session.")
		return
	gm.session.ask(prompt, {"beat": gm.beat, "state": scene.state.snapshot()})
	_set_hint("Sent patch request to session.")


func _reopen_statement(statement_id: String) -> void:
	var part: Node3D = world_view.statement_node(statement_id)
	if part != null:
		_open_for(part)
	else:
		close_inspector()


func _pick_patch(request: String) -> String:
	var text := request.to_lower()
	for option in PATCH_REPLIES:
		for needle in option.match:
			if text.contains(str(needle).to_lower()):
				return str(option.file)
	return ""


func _set_hint(text: String) -> void:
	_hint.text = text


func _escape(text: String) -> String:
	return text.replace("\\", "\\\\").replace("\"", "\\\"")


func _literal(value: Variant) -> String:
	match typeof(value):
		TYPE_STRING:
			return "\"%s\"" % _escape(str(value))
		TYPE_BOOL:
			return "true" if bool(value) else "false"
		TYPE_INT, TYPE_FLOAT:
			return str(value)
		TYPE_ARRAY, TYPE_DICTIONARY:
			return JSON.stringify(value)
	return "null"


func _same(left: Variant, right: Variant) -> bool:
	return JSON.stringify(left) == JSON.stringify(right)
