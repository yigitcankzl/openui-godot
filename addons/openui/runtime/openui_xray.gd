class_name OpenUIXRay
extends Control

## Reusable raw OpenUI Lang inspector. Attach it to any OpenUIView:
## `xray.attach(view, host)` where host is a Control or Node3D.

const PANEL_WIDTH := 440.0
const BG := Color("2a2117")
const PANEL := Color("2b2116")
const MUTED := Color("c9ae7c")
const CODE := Color("f4e3c0")
const ID := Color("f6cf72")
const COMPONENT := Color("8fd6b8")
const STRING := Color("f0a6a1")
const STATE := Color("a9c9ef")
const ACTION := Color("d8b0ef")
const LINK_COLORS := [Color("66d9ef"), Color("f6c453"), Color("ff7a90"), Color("8ee39b"), Color("c59cff")]

var view: Node
var active := false
var header_font: Font
var code_font: Font
var mode_label := "X-ray"
var _canvas_layer: CanvasLayer
var _panel := PanelContainer.new()
var _code := VBoxContainer.new()
var _title := Label.new()
var _stats := Label.new()
var _chip := Button.new()
var _outline := OpenUIXRayOutline.new()
var _source := ""
var _completed: Dictionary = {}
var _rows: Array[Control] = []
var _row_ids: Array[String] = []
var _hover_id := ""
var _blink := true
var _blink_timer := 0.0
var _flash_timer: Timer
var _panel_on_right := false
## Pixels kept free under the panel (a host with a bottom bar of its own, like a talk box); 0 = default height.
var bottom_reserve := 0.0
var _flash_until: Dictionary = {}
var _sync_queued := false
## The [X] hint chip is debug UI: hidden until X-ray is toggled, unless this is set or `-- debug` / OPENUI_DEBUG is present.
var debug_chip := OS.get_cmdline_user_args().has("debug") or OS.get_environment("OPENUI_DEBUG") != ""


func attach(target_view: Node, host: Node) -> OpenUIXRay:
	view = target_view
	if _canvas_layer == null:
		_canvas_layer = CanvasLayer.new()
		_canvas_layer.name = "OpenUIXRayLayer"
		_canvas_layer.layer = 20
		host.add_child(_canvas_layer)
		_canvas_layer.add_child(self)
		_build_ui()
	if not view.chunk_pushed.is_connected(_on_chunk): view.chunk_pushed.connect(_on_chunk)
	if not view.statement_completed.is_connected(_on_statement_completed): view.statement_completed.connect(_on_statement_completed)
	if not view.source_changed.is_connected(_on_source_changed): view.source_changed.connect(_on_source_changed)
	_source = view.program_text()
	if view is OpenUIView: _outline.attach(view as OpenUIView)
	_sync_source()
	return self


func set_view(target_view: Node) -> void:
	if view == target_view: return
	if view != null:
		if view.chunk_pushed.is_connected(_on_chunk): view.chunk_pushed.disconnect(_on_chunk)
		if view.statement_completed.is_connected(_on_statement_completed): view.statement_completed.disconnect(_on_statement_completed)
		if view.source_changed.is_connected(_on_source_changed): view.source_changed.disconnect(_on_source_changed)
	view = target_view
	_completed.clear()
	_source = view.program_text()
	view.chunk_pushed.connect(_on_chunk)
	view.statement_completed.connect(_on_statement_completed)
	view.source_changed.connect(_on_source_changed)
	if view is OpenUIView: _outline.attach(view as OpenUIView)
	_sync_source()


func toggle() -> void:
	set_active(not active)


func set_active(enabled: bool) -> void:
	active = enabled
	_chip.text = mode_label + ("  ON" if active else "  [X]")
	_chip.modulate = Color("ffe0a0") if active else Color("b8c7d1")
	_panel.visible = active
	_chip.visible = active or debug_chip
	if active:
		_sync_source()  # rows are only built while the panel shows
		_panel.position.x = _panel_hidden_x()
		var tween := create_tween()
		tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(_panel, "position:x", _panel_target_x(), 0.28)
	else:
		_panel.position.x = _panel_hidden_x()
	_outline.clear_hover()


func set_panel_side(on_right: bool) -> void:
	_panel_on_right = on_right
	if _panel == null: return
	_panel.position.x = _panel_target_x() if active else _panel_hidden_x()


func _panel_target_x() -> float:
	if not _panel_on_right: return 0.0
	return get_viewport_rect().size.x - PANEL_WIDTH - 24.0


func _panel_hidden_x() -> float:
	return _panel_target_x() + PANEL_WIDTH if _panel_on_right else -PANEL_WIDTH


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for id in _flash_until.keys():
		if now >= int(_flash_until[id]):
			_flash_until.erase(id)
			_sync_source()
	_blink_timer += delta
	if _blink_timer > 0.42:
		_blink_timer = 0.0
		_blink = not _blink
		_sync_source()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_X:
		toggle()
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	_chip.name = "XRayChip"
	_chip.text = mode_label + "  [X]"
	_chip.flat = true
	_chip.focus_mode = Control.FOCUS_NONE
	_chip.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_chip.position = Vector2(-56, 14)
	_chip.custom_minimum_size = Vector2(112, 32)
	_chip.add_theme_font_size_override("font_size", 14)
	_chip.pressed.connect(toggle)
	_chip.visible = debug_chip
	add_child(_chip)

	_panel.name = "XRayPanel"
	_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_panel.anchor_bottom = 0.88
	_panel.offset_left = 12
	_panel.offset_top = 164
	_panel.offset_right = PANEL_WIDTH
	_panel.offset_bottom = -12
	if bottom_reserve > 0.0:
		_panel.anchor_bottom = 1.0
		_panel.offset_bottom = -bottom_reserve
	_panel.grow_vertical = Control.GROW_DIRECTION_END
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(PANEL, 0.88)
	style.border_color = Color("b88a45")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	_title.text = "OPENUI LANG  /  STREAM"
	if header_font != null: _title.add_theme_font_override("font", header_font)
	_title.add_theme_font_size_override("font_size", 13)
	_title.add_theme_color_override("font_color", ID)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_title)
	_stats.add_theme_font_size_override("font_size", 11)
	_stats.add_theme_color_override("font_color", MUTED)
	heading.add_child(_stats)
	var legend := Label.new()
	legend.text = "ids   components   strings   $state   @actions"
	legend.add_theme_font_size_override("font_size", 11)
	legend.add_theme_color_override("font_color", MUTED)
	column.add_child(legend)
	var divider := HSeparator.new()
	column.add_child(divider)
	var scroll := ScrollContainer.new()
	scroll.name = "SourceScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_code.add_theme_constant_override("separation", 1)
	if code_font == null:
		var system_code_font := SystemFont.new()
		system_code_font.font_names = PackedStringArray(["DejaVu Sans Mono", "Liberation Mono", "monospace"])
		code_font = system_code_font
	_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code.custom_minimum_size = Vector2(PANEL_WIDTH - 42.0, 0)
	scroll.add_child(_code)
	var footer := Label.new()
	footer.text = "Completed statements flash beside their native object"
	footer.add_theme_font_size_override("font_size", 11)
	footer.add_theme_color_override("font_color", MUTED)
	column.add_child(footer)
	_panel.visible = false


func _on_chunk(text: String) -> void:
	_source += text
	_queue_sync()


func _on_source_changed(text: String) -> void:
	_source = text
	_completed.clear()
	_sync_source()


func _on_statement_completed(id: String) -> void:
	_completed[id] = true
	if active: _flash_until[id] = Time.get_ticks_msec() + 700
	_queue_sync()
	if active:
		if view is OpenUIView: _outline.outline_id(id, 0.46)
		else: _flash_world_marker(id)


## Several pushes in one frame rebuild the rows once.
func _queue_sync() -> void:
	if _sync_queued: return
	_sync_queued = true
	(func() -> void:
		_sync_queued = false
		_sync_source()).call_deferred()


func _sync_source() -> void:
	if view == null or _code == null: return
	# Hidden (the default), the panel keeps only the source text: rebuilding a row per line on
	# every streamed chunk and every cursor blink cost several ms per push in the web build.
	if not active: return
	for row in _rows:
		if is_instance_valid(row): row.queue_free()
	_rows.clear()
	_row_ids.clear()
	var lines := _source.split("\n")
	var open_id := _current_open_id(lines)
	for index in lines.size():
		var line := lines[index]
		var id := _statement_id(line)
		var parts := _line_parts(line)
		for part_index in parts.size():
			var row := PanelContainer.new()
			row.custom_minimum_size = Vector2(0, 23)
			row.mouse_filter = Control.MOUSE_FILTER_PASS
			row.mouse_entered.connect(_hover_line.bind(id))
			row.mouse_exited.connect(_unhover_line.bind(id))
			var code_line := HBoxContainer.new()
			code_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			code_line.add_theme_constant_override("separation", 0)
			for token in parts[part_index]:
				var label := Label.new()
				label.text = str(token.text)
				label.mouse_filter = Control.MOUSE_FILTER_IGNORE
				label.add_theme_font_override("font", code_font)
				label.add_theme_font_size_override("font_size", 13)
				var token_color := _token_color(str(token.kind))
				if _completed.has(id) and id != _hover_id: token_color = token_color.lerp(MUTED, 0.5)
				label.add_theme_color_override("font_color", token_color)
				code_line.add_child(label)
			if active and index == lines.size() - 1 and part_index == parts.size() - 1 and _blink:
				var caret := Label.new()
				caret.text = "▌"
				caret.add_theme_font_size_override("font_size", 13)
				caret.add_theme_color_override("font_color", ID)
				code_line.add_child(caret)
			row.add_child(code_line)
			row.add_theme_stylebox_override("panel", _row_style(id, id == open_id))
			_code.add_child(row)
			_rows.append(row)
			_row_ids.append(id)
	_stats.text = "%d lines  ·  %d complete" % [lines.size(), _completed.size()]
	if not _hover_id.is_empty(): _hover_line(_hover_id)


func _line_parts(line: String) -> Array:
	var parts: Array = [[]]
	var width := 0
	for token in tokenize_source(line):
		var token_text := str(token.text)
		for token_start in range(0, token_text.length(), 48):
			var piece := token.duplicate()
			piece.text = token_text.substr(token_start, 48)
			var token_width := str(piece.text).length()
			if width > 0 and width + token_width > 52:
				parts.append([])
				width = 0
			parts[parts.size() - 1].append(piece)
			width += token_width
	if parts.is_empty(): parts.append([])
	return parts


func _token_color(kind: String) -> Color:
	match kind:
		"id": return ID
		"component": return COMPONENT
		"string": return STRING
		"state": return STATE
		"action": return ACTION
	return CODE


func _hover_line(id: String) -> void:
	if id.is_empty(): return
	_hover_id = id
	if view is OpenUIView: _outline.outline_id(id)
	for i in _rows.size():
		_rows[i].add_theme_stylebox_override("panel", _row_style(_row_ids[i], _row_ids[i] == _current_open_id(_source.split("\n"))))


func _unhover_line(id: String) -> void:
	if _hover_id != id: return
	_hover_id = ""
	if view is OpenUIView: _outline.clear_hover()
	_sync_source()


func _row_style(id: String, is_open: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.52, 0.35, 0.16, 0.34) if is_open else Color(0, 0, 0, 0)
	if not id.is_empty() and _completed.has(id): box.bg_color = Color(1, 1, 1, 0.025)
	if _flash_until.has(id): box.bg_color = Color(_link_color(id), 0.34)
	if id == _hover_id: box.bg_color = Color(0.54, 0.38, 0.18, 0.3)
	box.set_corner_radius_all(3)
	return box


func _flash_world_marker(id: String) -> void:
	if view == null or not view.has_method("statement_node"): return
	var target := view.call("statement_node", id) as Node3D
	if target == null: return
	var marker := MeshInstance3D.new()
	marker.name = "StreamMarker_" + id.validate_node_name()
	var mesh := SphereMesh.new()
	mesh.radius = 0.055
	mesh.height = 0.11
	marker.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = _link_color(id)
	material.emission_enabled = true
	material.emission = _link_color(id)
	material.emission_energy_multiplier = 4.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = material
	view.add_child(marker)
	marker.global_position = target.global_position + Vector3(0, 0.65, 0)
	marker.scale = Vector3.ZERO
	var tween := marker.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(marker, "scale", Vector3.ONE, 0.14)
	tween.tween_property(marker, "scale", Vector3.ZERO, 0.38).set_delay(0.18)
	tween.tween_callback(marker.queue_free)


func _link_color(id: String) -> Color:
	return LINK_COLORS[absi(id.hash()) % LINK_COLORS.size()]


func _current_open_id(lines: Array) -> String:
	for index in range(lines.size() - 1, -1, -1):
		var id := _statement_id(str(lines[index]))
		if not id.is_empty() and not _completed.has(id): return id
	return ""


func _statement_id(line: String) -> String:
	var regex := RegEx.new()
	regex.compile("^\\s*([A-Za-z_$][A-Za-z0-9_$]*)\\s*=")
	var result := regex.search(line)
	return str(result.get_string(1)) if result != null else ""


static func tokenize_source(source: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var lines := source.split("\n")
	for line_index in lines.size():
		var line := str(lines[line_index])
		var i := 0
		while i < line.length():
			var start := i
			var kind := "plain"
			var c := line[i]
			if c == "\"" or c == "'":
				kind = "string"
				var quote := c
				i += 1
				while i < line.length():
					if line[i] == "\\": i += 2; continue
					var closed := line[i] == quote
					i += 1
					if closed: break
			elif c == "$":
				kind = "state"
				i += 1
				while i < line.length() and _is_word(line[i]): i += 1
			elif c == "@":
				kind = "action"
				i += 1
				while i < line.length() and _is_word(line[i]): i += 1
			elif _is_word_start(c):
				i += 1
				while i < line.length() and _is_word(line[i]): i += 1
				var tail := line.substr(i).lstrip(" \t")
				if tail.begins_with("("): kind = "component"
				elif line.substr(0, start).strip_edges().is_empty() and line.substr(i).lstrip(" \t").begins_with("="): kind = "id"
			else:
				i += 1
			result.append({"line": line_index, "kind": kind, "text": line.substr(start, i - start)})
	return result


static func colorize_line(line: String) -> String:
	var result := ""
	for token in tokenize_source(line):
		var color := "#dbe7ed"
		match str(token.kind):
			"id": color = "#ffd479"
			"component": color = "#78d6c1"
			"string": color = "#e9a6a6"
			"state": color = "#9fc9ff"
			"action": color = "#d3a6ff"
		result += "[color=%s]%s[/color]" % [color, _escape_bbcode(str(token.text))]
	return result


static func _escape_bbcode(value: String) -> String:
	return value.replace("[", "[[").replace("]", "]]" )


static func _is_word_start(c: String) -> bool:
	return c == "_" or c == "$" or c.unicode_at(0) >= 65 and c.unicode_at(0) <= 90 or c.unicode_at(0) >= 97 and c.unicode_at(0) <= 122


static func _is_word(c: String) -> bool:
	return _is_word_start(c) or c.unicode_at(0) >= 48 and c.unicode_at(0) <= 57
