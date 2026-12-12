class_name OpenUIPartInspector
extends CanvasLayer

## In-game editor for one generated world part, styled by the active OpenUIWorldTheme.
## Every control writes through OpenUIWorldView.edit_part(), so the OpenUI Lang statement stays
## the source of truth; the panel shows that statement live, with the changed arguments lit.
##
##   var inspector := OpenUIPartInspector.new()
##   add_child(inspector)
##   inspector.setup(world_view)
##   inspector.open(part)          # any node returned by world_view.statement_node()
##
## Drag the selected part on its table plane with the left mouse button; Q / E turn it.

signal closed
signal ask_requested(statement_id: String, request: String)

const PANEL_WIDTH := 384.0
const THUMB := 46
const WORLD_BAKER := preload("res://addons/openui_world/openui_world_baker.gd")
## Human labels and widgets per part type: [param, label, kind, extra...].
## kind: text | multiline | int (min, max, step) | choice (options) | toggle.
const FIELDS := {
	"Enemy": [["name", "Name", "text"], ["hp", "Health", "int", 0, 999, 1], ["max_hp", "Max health", "int", 1, 999, 1], ["level", "Level", "int", 0, 20, 1]],
	"Item": [["name", "Name", "text"], ["price", "Price", "int", 0, 9999, 5], ["rarity", "Rarity", "choice", ["common", "fine", "rare", "relic"]], ["desc", "Description", "text"]],
	"Dice": [["sides", "Die", "choice", ["d6", "d20"]], ["count", "How many", "int", 1, 5, 1]],
	"Note": [["title", "Title", "text"], ["body", "Text", "multiline"], ["reward", "Reward", "text"], ["difficulty", "Difficulty", "text"]],
	"ChoiceCard": [["label", "Label", "text"], ["hint", "Hint", "text"]],
	"CoinPile": [["amount", "Gold", "int", 0, 9999, 5]],
	"Say": [["speaker", "Speaker", "text"], ["text", "Line", "multiline"]],
	"PriceTag": [["text", "Text", "text"], ["price", "Price", "int", 0, 9999, 5]],
	"Prop": [["label", "Label", "text"]],
}
const SWATCHES := ["", "ink", "accent", "danger", "success", "muted", "#5b7fa6", "#3d3a37"]

var view: OpenUIWorldView
var target: Node3D
var statement_id := ""
var part_type := ""
## Shows the "Ask the model" line. Hosts with no model behind them (replay mode) turn it off, so the
## panel never offers a request that nothing could answer; direct edits still work.
var ask_enabled := true

var _theme: OpenUIWorldTheme
var _panel := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _body := VBoxContainer.new()
var _kicker := Label.new()
var _title := Label.new()
var _code := RichTextLabel.new()
var _code_box := PanelContainer.new()
var _status := Label.new()
var _ask := LineEdit.new()
var _thumbs: Dictionary = {}
var _thumb_buttons: Dictionary = {}
var _swatch_buttons: Array[Button] = []
var _field_widgets: Dictionary = {}
var _size_slider: HSlider
var _size_value: Label
var _drag_active := false
var _drag_plane_y := 0.0
var _drag_grab := Vector3.ZERO
var _drag_start_offset := Vector3.ZERO
var _last_source := ""
var _building := false
var _ring: MeshInstance3D


func setup(world_view: OpenUIWorldView) -> void:
	view = world_view
	layer = 24
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_shell()
	_panel.visible = false
	if view != null:
		view.part_edited.connect(func(id: String, _statement: String, _changes: Dictionary) -> void:
			if id == statement_id: _refresh_code(true))
		view.source_changed.connect(func(_text: String) -> void:
			if _panel.visible: _refresh_code(true))
		view.theme_changed.connect(func(next: OpenUIWorldTheme) -> void:
			_thumbs.clear()
			if _panel.visible and is_instance_valid(target): open(target)
			else: _apply_theme(next))
	set_process_unhandled_input(true)


func is_open() -> bool:
	return _panel.visible


func open(part: Node3D) -> void:
	if view == null or part == null: return
	target = part
	statement_id = str(part.get_meta("openui_statement_id", ""))
	part_type = str(part.get_meta("openui_type", ""))
	_theme = view.current_theme()
	_building = true
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_thumb_buttons.clear()
	_swatch_buttons.clear()
	_field_widgets.clear()
	_build_header()
	_build_code()
	var params := view.part_parameters(part_type)
	_build_fields(params)
	if not _model_param(params).is_empty() and _theme != null and not _theme.visual_keys(part_type).is_empty(): _build_models(_model_param(params))
	if params.has("tint"): _build_colours()
	_build_size(params.has("scale"))
	_build_actions()
	_apply_theme(_theme)
	_building = false
	_last_source = ""
	_panel.visible = true
	_show_ring(true)
	if view.interactor != null: view.interactor.focus_part(null)
	_refresh_code(false)
	_status.text = "Drag the part on the table · Q / E turn · Esc close"


func close() -> void:
	_panel.visible = false
	_show_ring(false)
	_drag_active = false
	target = null
	statement_id = ""
	closed.emit()


func set_status(text: String) -> void:
	_status.text = text


# --- layout ---------------------------------------------------------------

func _build_shell() -> void:
	add_child(_panel)
	_panel.name = "PartInspector"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -PANEL_WIDTH - 20.0
	_panel.offset_right = -20.0
	_panel.offset_top = 76.0
	_panel.offset_bottom = -46.0
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_child(_scroll)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override("margin_right", 12)
	_scroll.add_child(inset)
	inset.add_child(_body)


func _build_header() -> void:
	var row := HBoxContainer.new()
	_body.add_child(row)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", -2)
	row.add_child(titles)
	_kicker = Label.new()
	_kicker.text = "%s  ·  %s" % [_caps(part_type), statement_id]
	_kicker.set_meta("role", "caption")
	titles.add_child(_kicker)
	_title = Label.new()
	_title.text = _display_name()
	_title.set_meta("role", "title")
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.clip_text = true
	titles.add_child(_title)
	var close_button := _button("Close", func() -> void: close())
	close_button.set_meta("role", "quiet")
	close_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(close_button)


## The parameter a thumbnail grid picks: an Enemy/Item "model", a Prop's scenery "key".
func _model_param(params: Array[String]) -> String:
	if params.has("model"): return "model"
	if part_type == "Prop" and params.has("key"): return "key"
	return ""


func _build_models(param := "model") -> void:
	_body.add_child(_caption("Scenery" if param == "key" else "Model"))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	_body.add_child(grid)
	var current := str(_props().get(param, ""))
	for key in _theme.visual_keys(part_type):
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		var button := Button.new()
		button.custom_minimum_size = Vector2(THUMB + 10, THUMB + 10)
		button.focus_mode = Control.FOCUS_NONE
		button.toggle_mode = true
		button.button_pressed = key == current
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.expand_icon = true
		button.tooltip_text = key
		button.set_meta("role", "thumb")
		button.pressed.connect(_set_param.bind(param, key))
		cell.add_child(button)
		var name := Label.new()
		name.text = _short_key(key)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.custom_minimum_size = Vector2(THUMB + 10, 0)
		name.clip_text = true
		name.set_meta("role", "tiny")
		cell.add_child(name)
		grid.add_child(cell)
		_thumb_buttons[key] = button
	_render_thumbs()


func _build_colours() -> void:
	_body.add_child(_caption("Colour"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_body.add_child(row)
	var current := str(_props().get("tint", ""))
	for entry in SWATCHES:
		var value := _swatch_hex(entry)
		var swatch := Button.new()
		swatch.custom_minimum_size = Vector2(30, 30)
		swatch.focus_mode = Control.FOCUS_NONE
		swatch.toggle_mode = true
		swatch.tooltip_text = "No tint" if value.is_empty() else value
		swatch.text = "–" if value.is_empty() else ""
		swatch.set_meta("swatch", value)
		swatch.button_pressed = value == current or (value.is_empty() and current.is_empty())
		swatch.pressed.connect(_set_param.bind("tint", value))
		row.add_child(swatch)
		_swatch_buttons.append(swatch)


func _build_size(signature_scale: bool) -> void:
	var head := HBoxContainer.new()
	_body.add_child(head)
	var caption := _caption("Size  ·  turn  ·  drag on table")
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(caption)
	_size_value = Label.new()
	_size_value.set_meta("role", "value")
	head.add_child(_size_value)
	var current := float(_props().get("scale", 1.0)) if signature_scale else float(view.placement_of(statement_id).get("size", 1.0))
	if current <= 0.0: current = 1.0
	_size_slider = HSlider.new()
	_size_slider.min_value = 0.5
	_size_slider.max_value = 2.5
	_size_slider.step = 0.05
	_size_slider.value = current
	_size_slider.custom_minimum_size = Vector2(0, 22)
	_size_slider.focus_mode = Control.FOCUS_NONE
	_size_value.text = "%.2f×" % current
	_size_slider.value_changed.connect(func(value: float) -> void:
		_size_value.text = "%.2f×" % value
		if not _building: view.edit_part(statement_id, {"size": snappedf(value, 0.05)}))
	_size_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_size_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_body.add_child(row)
	row.add_child(_size_slider)
	var left := _button("← 15°", func() -> void: _turn(-15.0))
	left.tooltip_text = "Turn left 15° (Q)"
	left.set_meta("role", "step")
	row.add_child(left)
	var right := _button("15° →", func() -> void: _turn(15.0))
	right.tooltip_text = "Turn right 15° (E)"
	right.set_meta("role", "step")
	row.add_child(right)
	var reset := _button("Reset", func() -> void: view.edit_part(statement_id, {"offset": Vector3.ZERO, "yaw": 0.0}))
	reset.tooltip_text = "Put it back where the program placed it"
	reset.set_meta("role", "quiet")
	row.add_child(reset)


func _build_fields(params: Array[String]) -> void:
	var spec: Array = FIELDS.get(part_type, [])
	if spec.is_empty():
		# Host-registered part: derive plain fields from its signature.
		for param in params:
			if param in ["action", "anchor", "model", "tint", "scale", "children", "nodes", "paths"]: continue
			spec.append([param, param.replace("_", " ").capitalize(), "text"])
	if spec.is_empty(): return
	_body.add_child(_caption("Properties"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(grid)
	var props := _props()
	for entry in spec:
		var param := str(entry[0])
		if not params.has(param): continue
		var label := Label.new()
		label.text = str(entry[1])
		if part_type == "CoinPile" and param == "amount" and _theme != null: label.text = _theme.word("currency").capitalize()
		label.set_meta("role", "field")
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(label)
		var widget := _field_widget(entry, props.get(param, null))
		widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(widget)
		_field_widgets[param] = widget


func _field_widget(entry: Array, value: Variant) -> Control:
	var param := str(entry[0])
	match str(entry[2]):
		"int":
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			var number := LineEdit.new()
			number.text = str(int(value)) if value != null and str(value).is_valid_float() else str(entry[3])
			number.alignment = HORIZONTAL_ALIGNMENT_CENTER
			number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			number.custom_minimum_size = Vector2(56, 0)
			var lo := int(entry[3])
			var hi := int(entry[4])
			var step := int(entry[5])
			var commit := func(next: int) -> void:
				next = clampi(next, lo, hi)
				number.text = str(next)
				_set_param(param, next)
			number.text_submitted.connect(func(text: String) -> void: commit.call(int(text)))
			number.focus_exited.connect(func() -> void:
				if number.text.is_valid_int() and number.text != str(_props().get(param, "")): commit.call(int(number.text)))
			var minus := _button("−", func() -> void: commit.call(int(number.text) - step))
			minus.set_meta("role", "step")
			var plus := _button("+", func() -> void: commit.call(int(number.text) + step))
			plus.set_meta("role", "step")
			row.add_child(minus)
			row.add_child(number)
			row.add_child(plus)
			return row
		"choice":
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 0)
			var group := ButtonGroup.new()
			for option in entry[3]:
				var segment := Button.new()
				segment.text = str(option)
				segment.toggle_mode = true
				segment.button_group = group
				segment.focus_mode = Control.FOCUS_NONE
				segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				segment.button_pressed = str(value if value != null else (entry[3] as Array)[0]) == str(option)
				segment.set_meta("role", "segment")
				segment.pressed.connect(_set_param.bind(param, str(option)))
				row.add_child(segment)
			return row
		"multiline":
			var text := TextEdit.new()
			text.text = str(value if value != null else "")
			text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			text.custom_minimum_size = Vector2(0, 74)
			text.focus_exited.connect(func() -> void:
				if text.text != str(_props().get(param, "")): _set_param(param, text.text))
			return text
		"toggle":
			var check := CheckButton.new()
			check.button_pressed = bool(value)
			check.toggled.connect(func(on: bool) -> void: _set_param(param, on))
			return check
	var line := LineEdit.new()
	line.text = str(value if value != null else "")
	line.select_all_on_focus = true
	line.text_submitted.connect(func(text: String) -> void: _set_param(param, text))
	line.focus_exited.connect(func() -> void:
		if line.text != str(_props().get(param, "")): _set_param(param, line.text))
	return line


func _build_code() -> void:
	var head := HBoxContainer.new()
	_body.add_child(head)
	var caption := _caption("OpenUI Lang")
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(caption)
	var live := Label.new()
	live.text = "edits rewrite this line"
	live.set_meta("role", "tiny")
	head.add_child(live)
	_code_box = PanelContainer.new()
	_code_box.set_meta("role", "code")
	_body.add_child(_code_box)
	_code = RichTextLabel.new()
	_code.bbcode_enabled = true
	_code.fit_content = true
	_code.scroll_active = false
	_code.selection_enabled = true
	_code.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_code_box.add_child(_code)


func _build_actions() -> void:
	_ask = LineEdit.new()
	_ask.placeholder_text = "Ask the model: make it tougher"
	_ask.text_submitted.connect(func(text: String) -> void:
		if text.strip_edges().is_empty(): return
		ask_requested.emit(statement_id, text.strip_edges())
		_ask.clear())
	_ask.visible = ask_enabled
	_body.add_child(_ask)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_body.add_child(row)
	row.add_child(_button("Duplicate", func() -> void:
		var result := view.duplicate_part(statement_id)
		_status.text = "Added %s" % str(result.get("id", "")) if str(result.get("status", "")) == "ok" else "Could not duplicate (%s)" % str(result.get("status", ""))))
	var delete := _button("Delete", func() -> void:
		var id := statement_id
		if str(view.delete_part(id).get("status", "")) == "ok": close()
		else: _status.text = "Could not delete %s" % id)
	delete.set_meta("role", "danger")
	row.add_child(delete)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var bake := _button("Bake .tscn", func() -> void:
		var result := WORLD_BAKER.save_view(view, "part_inspector", bake_context())
		_status.text = "Baked to %s" % str(result.get("path", "")) if str(result.get("status", "")) == "ok" else "Bake failed · %s" % str(result.get("status", "")))
	bake.set_meta("role", "primary")
	row.add_child(bake)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.set_meta("role", "tiny")
	_body.add_child(_status)


## The host's stage (table, lamps, a themed set) for the bake, when the view's parent offers
## bake_context(), so the baked scene plays as it looked rather than as bare parts.
func bake_context() -> Array:
	var host := view.get_parent() if view != null else null
	if host != null and host.has_method("bake_context"):
		var context: Variant = host.call("bake_context")
		if context is Array: return context
	return []


func _caption(text: String) -> Label:
	var label := Label.new()
	label.text = _caps(text)
	label.set_meta("role", "caption")
	# a wide (monospace) caption face must never push the panel past the screen edge
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label


func _rule() -> Control:
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0, 1)
	line.set_meta("role", "rule")
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button


func _process(_delta: float) -> void:
	if _ring == null or not _ring.visible: return
	if target == null or not is_instance_valid(target):
		_ring.visible = false
		return
	# Ring the part's own base (plinth, mini base) when it has one, else its solid bounds.
	var base := target.find_child("Plinth", true, false) as Node3D
	if base == null: base = target.find_child("MiniBase", true, false) as Node3D
	var box := _bounds(base if base != null and base.is_visible_in_tree() else target, true)
	var radius := clampf(sqrt(box.size.x * box.size.z) * 0.68, 0.06, 1.0)
	_ring.global_position = Vector3(box.get_center().x, target.global_position.y + 0.004, box.get_center().z)
	_ring.scale = Vector3.ONE * (radius / 0.44)
	_ring.rotation.y += _delta * 0.6


## A thin accent ring on the table under the selected part (not part of the program, never baked).
func _show_ring(on: bool) -> void:
	if on and _ring == null and view != null:
		_ring = MeshInstance3D.new()
		_ring.name = "InspectorSelection"
		var torus := TorusMesh.new()
		torus.inner_radius = 0.425
		torus.outer_radius = 0.45
		torus.rings = 48
		torus.ring_segments = 4
		_ring.mesh = torus
		_ring.scale = Vector3.ONE
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.emission_enabled = true
		_ring.material_override = material
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.set_meta("openui_bake_skip", true)
		view.get_parent().add_child(_ring)
	if _ring != null:
		_ring.visible = on
		var accent := _theme.color("accent") if _theme != null else Color("e8913a")
		var material := _ring.material_override as StandardMaterial3D
		material.albedo_color = accent
		material.emission = accent
		material.emission_energy_multiplier = 1.4


# --- editing --------------------------------------------------------------

func _set_param(param: String, value: Variant) -> void:
	if _building or view == null or statement_id.is_empty(): return
	var result := view.edit_part(statement_id, {param: value})
	if str(result.get("status", "")) != "ok":
		_status.text = "Edit rejected (%s)" % str(result.get("status", ""))
		return
	target = view.statement_node(statement_id)
	_sync_field(param, value)
	if param == "name" or param == "title" or param == "label": _title.text = _display_name()
	if param == "model" or (param == "key" and part_type == "Prop"):
		for key in _thumb_buttons: (_thumb_buttons[key] as Button).button_pressed = key == str(value)
	if param == "tint":
		for swatch in _swatch_buttons: swatch.button_pressed = str(swatch.get_meta("swatch")) == str(value)
	_status.text = "%s → %s" % [param, str(value)]


## Keeps a text field in step when a value arrives from elsewhere (stepper, script, patch).
func _sync_field(param: String, value: Variant) -> void:
	var widget: Control = _field_widgets.get(param)
	if widget == null: return
	for line in ([widget] if widget is LineEdit else widget.find_children("*", "LineEdit", true, false)):
		if not (line as LineEdit).has_focus(): (line as LineEdit).text = str(value)


func _turn(degrees: float) -> void:
	var yaw := float(view.placement_of(statement_id).get("yaw", 0.0)) + degrees
	view.edit_part(statement_id, {"yaw": wrapf(yaw, -180.0, 180.0)})


func _props() -> Dictionary:
	var node := view.statement_node(statement_id) if view != null else null
	return node.get_meta("openui_props", {}) if node != null else {}


func _display_name() -> String:
	var props := _props()
	for key in ["name", "title", "label", "speaker", "text"]:
		if props.has(key) and not str(props[key]).is_empty(): return str(props[key])
	if part_type == "Dice": return "%s × %d" % [str(props.get("sides", "d20")), int(props.get("count", 1))]
	if part_type == "CoinPile": return _theme.price_text(int(props.get("amount", 0))) if _theme != null else "%d gold" % int(props.get("amount", 0))
	return statement_id


func _refresh_code(changed: bool) -> void:
	if view == null or statement_id.is_empty() or _code == null: return
	var source := view.statement_source(statement_id)
	if source == _last_source and not _code.text.is_empty(): return  # keep the last change lit
	_code.text = _highlight(source, _last_source if changed else source)
	_last_source = source
	if changed and _code_box != null:
		var flash := _code_box.create_tween()
		_code_box.modulate = Color(1.25, 1.12, 0.95)
		flash.tween_property(_code_box, "modulate", Color.WHITE, 0.6)


## Minimal OpenUI Lang highlighter: id, component, strings, numbers, comments; arguments that
## differ from the previous version are underlined in the accent colour.
func _highlight(source: String, previous: String) -> String:
	var c_id := _hex("accent")
	var c_type := _ui_color("ink", _theme.overlay_ink()).to_html(false) if _theme != null else "ffffff"
	var c_str := _ui_color("string", _theme.overlay_ink().lerp(_theme.color("success"), 0.55)).to_html(false) if _theme != null else "c8d6a0"
	var c_num := _hex("accent")
	var c_punct := _ui_color("muted", _theme.color("muted")).to_html(false) if _theme != null else "a9a18f"
	var lines: Array[String] = []
	var old_args := _args_of(previous)
	for raw_line in source.split("\n"):
		if raw_line.strip_edges().begins_with("#"):
			lines.append("[color=#%s][i]%s[/i][/color]" % [c_punct, _escape(raw_line)])
			continue
		var eq := raw_line.find("=")
		var open := raw_line.find("(")
		if eq < 0 or open < eq:
			lines.append(_escape(raw_line))
			continue
		var head := "[color=#%s]%s[/color] [color=#%s]=[/color] [color=#%s][b]%s[/b][/color][color=#%s]([/color]" % [
			c_id, _escape(raw_line.substr(0, eq).strip_edges()), c_punct, c_type,
			_escape(raw_line.substr(eq + 1, open - eq - 1).strip_edges()), c_punct]
		var args := _args_of(raw_line)
		var parts: Array[String] = []
		for i in args.size():
			var arg := args[i]
			var color := c_str if arg.begins_with("\"") else (c_num if arg.is_valid_float() else c_type)
			var piece := "[color=#%s]%s[/color]" % [color, _escape(arg)]
			if previous != source and (i >= old_args.size() or old_args[i] != arg):
				piece = "[bgcolor=#%s40][u]%s[/u][/bgcolor]" % [c_id, piece]
			parts.append(piece)
		lines.append(head + ("[color=#%s], [/color]" % c_punct).join(parts) + "[color=#%s])[/color]" % c_punct)
	return "\n".join(lines)


func _args_of(statement: String) -> Array[String]:
	var first := statement.split("\n")[0]
	var open := first.find("(")
	var close := first.rfind(")")
	if open < 0 or close <= open: return []
	return OpenUIWorldView._split_args(first.substr(open + 1, close - open - 1))


# --- direct manipulation ----------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not _panel.visible or target == null or not is_instance_valid(target): return
	if event is InputEventKey and event.pressed and not event.echo:
		if get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit: return
		match event.keycode:
			KEY_ESCAPE:
				close()
				get_viewport().set_input_as_handled()
			KEY_Q:
				_turn(-15.0)
				get_viewport().set_input_as_handled()
			KEY_E:
				_turn(15.0)
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var hit := _plane_point(event.position, target.global_position.y)
			if hit == null or (hit as Vector3).distance_to(target.global_position) > 0.35 * maxf(target.global_basis.get_scale().x, 0.4): return
			_drag_active = true
			_drag_plane_y = target.global_position.y
			_drag_grab = hit
			_drag_start_offset = view.placement_of(statement_id).get("offset", Vector3.ZERO)
			get_viewport().set_input_as_handled()
		elif _drag_active:
			_drag_active = false
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _drag_active:
		var hit := _plane_point(event.position, _drag_plane_y)
		if hit == null: return
		var delta: Vector3 = (hit as Vector3) - _drag_grab
		# Offsets live in the anchor's frame (orthonormal), so undo the part's own yaw.
		var basis := target.get_parent_node_3d().global_basis.orthonormalized() if target.get_parent_node_3d() != null else Basis()
		var local := basis.inverse() * delta
		view.edit_part(statement_id, {"offset": _drag_start_offset + Vector3(local.x, 0.0, local.z)})
		get_viewport().set_input_as_handled()


func _plane_point(screen: Vector2, height: float) -> Variant:
	var camera := get_viewport().get_camera_3d()
	if camera == null: return null
	var plane := Plane(Vector3.UP, height)
	return plane.intersects_ray(camera.project_ray_origin(screen), camera.project_ray_normal(screen))


# --- thumbnails ---------------------------------------------------------------

## Renders each model option of the theme once, in its own little lit world, and caches it.
func _render_thumbs() -> void:
	var keys: Array[String] = []
	for key in _thumb_buttons: keys.append(key)
	for key in keys:
		var cache_key := "%s/%s/%s" % [_theme.id, part_type, key]
		# A theme whose visuals are flat art (paper cutouts) shows the art itself.
		var art := _theme.visual(part_type, key)
		if art is Texture2D: _thumbs[cache_key] = art
		if _thumbs.has(cache_key):
			(_thumb_buttons[key] as Button).icon = _thumbs[cache_key]
	if DisplayServer.get_name() == "headless": return
	_render_missing(keys)


func _render_missing(keys: Array[String]) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(THUMB * 2, THUMB * 2)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var stage := Node3D.new()
	viewport.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = _theme.fill_light_color if _theme != null else Color("8294b5")
	env.environment.ambient_light_energy = 0.7
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	stage.add_child(env)
	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-38, -32, 0)
	key_light.light_color = _theme.key_light_color if _theme != null else Color.WHITE
	key_light.light_energy = 1.5
	stage.add_child(key_light)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 150, 0)
	rim.light_color = _theme.fill_light_color if _theme != null else Color("8294b5")
	rim.light_energy = 1.2
	stage.add_child(rim)
	var camera := Camera3D.new()
	camera.fov = 30.0
	stage.add_child(camera)
	camera.current = true
	for key in keys:
		var cache_key := "%s/%s/%s" % [_theme.id, part_type, key]
		if _thumbs.has(cache_key): continue
		var subject := _thumb_subject(key)
		if subject == null: continue
		stage.add_child(subject)
		await get_tree().process_frame
		var box := _bounds(subject)
		var center := box.get_center()
		var radius := maxf(box.size.length() * 0.5, 0.05)
		var distance := radius / sin(deg_to_rad(camera.fov * 0.5)) * 0.82
		var direction := Vector3(0.35, 0.42, 1.0).normalized()
		camera.look_at_from_position(center + direction * distance, center, Vector3.UP)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if not is_instance_valid(viewport): return
		var image := viewport.get_texture().get_image()
		_thumbs[cache_key] = ImageTexture.create_from_image(image)
		if _thumb_buttons.has(key) and is_instance_valid(_thumb_buttons[key]):
			(_thumb_buttons[key] as Button).icon = _thumbs[cache_key]
		stage.remove_child(subject)
		subject.queue_free()
	viewport.queue_free()


func _thumb_subject(key: String) -> Node3D:
	# A theme can stage its own thumbnail (the sci-fi theme lights its figures as holograms).
	# Both are wrapped in a holder, since the framing measures the meshes below the subject.
	if _theme.has_method("thumbnail_subject"):
		var staged: Variant = _theme.call("thumbnail_subject", part_type, key)
		if staged is Node3D: return _holder(staged as Node3D)
	var visual := _theme.visual(part_type, key)
	if visual is Mesh:
		var mesh_node := MeshInstance3D.new()
		mesh_node.mesh = visual as Mesh
		return _holder(mesh_node)
	var packed := visual as PackedScene
	if packed == null: return null
	var node := packed.instantiate() as Node3D
	var figure_shader: Variant = _theme.style(part_type, "figure_shader", null)
	if figure_shader is Shader:
		for mesh_node in node.find_children("*", "MeshInstance3D", true, false):
			var mesh := mesh_node as MeshInstance3D
			if mesh.mesh == null or mesh.name.contains("Eyes"): continue
			for i in mesh.mesh.get_surface_count():
				var source := mesh.get_active_material(i) as StandardMaterial3D
				if source == null: continue
				var figure := ShaderMaterial.new()
				figure.shader = figure_shader
				figure.set_shader_parameter("source_texture", source.albedo_texture)
				figure.set_shader_parameter("source_tint", source.albedo_color)
				for param in ["figure_light", "figure_dark", "paint"]:
					var value: Variant = _theme.style(part_type, param, null)
					if value != null: figure.set_shader_parameter(param, value)
				mesh.set_surface_override_material(i, figure)
	for light in node.find_children("*", "Light3D", true, false): (light as Light3D).visible = false
	return node


static func _holder(subject: Node3D) -> Node3D:
	var holder := Node3D.new()
	holder.add_child(subject)
	return holder


## Bounds of the visible solid meshes; solid_only skips overlays (nameplates, glows) that cast no shadow.
func _bounds(root: Node3D, solid_only := false) -> AABB:
	var box := AABB()
	var first := true
	for mesh_node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := mesh_node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree(): continue
		if solid_only and mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: continue
		var world := mesh.global_transform * mesh.get_aabb()
		box = world if first else box.merge(world)
		first = false
	return box


# --- styling ----------------------------------------------------------------

func _apply_theme(theme_res: OpenUIWorldTheme) -> void:
	if theme_res == null: return
	_theme = theme_res
	var ui := theme_res.make_ui_theme(15)
	_panel.theme = ui
	var bg := theme_res.color("bg")
	var accent := theme_res.color("accent")
	var ink := _ui_color("ink", theme_res.overlay_ink())
	var muted := _ui_color("muted", theme_res.color("muted"))
	var outline := _ui_color("rule", theme_res.color("outline"))
	var sheet := _ui_color("panel", Color(bg, 0.95))
	var shadow_offset: Variant = theme_res.style("Inspector", "shadow_offset", Vector2.ZERO)
	var shell := StyleBoxFlat.new()
	shell.bg_color = Color(bg, 0.95)
	shell.border_color = Color(outline, 1.0)
	shell.set_border_width_all(1)
	shell.border_width_left = 3
	shell.border_color = outline
	shell.set_corner_radius_all(2)
	shell.content_margin_left = 20
	shell.content_margin_right = 16
	shell.content_margin_top = 16
	shell.content_margin_bottom = 14
	shell.shadow_color = Color(0, 0, 0, 0.55)
	shell.shadow_size = 18
	_panel.add_theme_stylebox_override("panel", shell)
	var accent_edge := StyleBoxFlat.new()
	accent_edge.bg_color = sheet
	accent_edge.border_color = accent
	accent_edge.border_width_left = 3
	accent_edge.border_width_top = 0
	if theme_res.style("Inspector", "ruled", false):
		# A printed sheet: a thin ink rule all round instead of the accent spine.
		accent_edge.border_color = outline
		accent_edge.set_border_width_all(int(theme_res.style("Inspector", "rule_width", 2)))
	_cut(accent_edge, 1.0)
	accent_edge.content_margin_left = 20
	accent_edge.content_margin_right = 16
	accent_edge.content_margin_top = 16
	accent_edge.content_margin_bottom = 14
	accent_edge.shadow_color = _ui_color("shadow", Color(0, 0, 0, 0.55))
	accent_edge.shadow_size = int(theme_res.style("Inspector", "shadow_size", 18))
	if shadow_offset is Vector2: accent_edge.shadow_offset = shadow_offset
	_panel.add_theme_stylebox_override("panel", accent_edge)
	for node in _panel.find_children("*", "Control", true, false):
		var role := str(node.get_meta("role", ""))
		if node is Label:
			var label := node as Label
			match role:
				"title": _label(label, theme_res.font(true), 30, ink)
				"caption": _label(label, theme_res.bold_font(), 11, muted)
				"field": _label(label, theme_res.font(), 15, Color(ink, 0.82))
				"value": _label(label, theme_res.bold_font(), 13, accent)
				"tiny": _label(label, theme_res.font(), 12, Color(muted, 0.95))
				_: _label(label, theme_res.font(), 15, ink)
		elif node is ColorRect and role == "rule":
			(node as ColorRect).color = Color(outline, 0.9)
		elif node is PanelContainer and role == "code":
			var code_box := StyleBoxFlat.new()
			code_box.bg_color = _ui_color("code", bg.darkened(0.45))
			code_box.border_color = Color(outline, 0.8)
			code_box.set_border_width_all(1)
			code_box.border_width_left = 2
			code_box.border_color = Color(accent, 0.5)
			code_box.set_content_margin_all(10)
			_cut(code_box, 0.5)
			(node as PanelContainer).add_theme_stylebox_override("panel", code_box)
		elif node is Button:
			_style_button(node as Button, role, theme_res)
	if _code != null:
		_code.add_theme_font_override("normal_font", theme_res.font())
		_code.add_theme_font_override("bold_font", theme_res.bold_font())
		_code.add_theme_font_override("italics_font", theme_res.font())
		_code.add_theme_font_size_override("normal_font_size", 14)
		_code.add_theme_font_size_override("bold_font_size", 14)
		_code.add_theme_font_size_override("italics_font_size", 13)
		_code.add_theme_color_override("default_color", ink)
	if _size_slider != null: _style_slider(_size_slider, theme_res)
	var bar := _scroll.get_v_scroll_bar()
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(outline, 0.9)
	grab.set_corner_radius_all(2)
	grab.content_margin_left = 2
	grab.content_margin_right = 2
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", grab)
	bar.add_theme_stylebox_override("grabber_pressed", grab)
	bar.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	bar.custom_minimum_size = Vector2(4, 0)
	for swatch in _swatch_buttons: _style_swatch(swatch, theme_res)
	_refresh_code(false)


func _style_button(button: Button, role: String, theme_res: OpenUIWorldTheme) -> void:
	var accent := theme_res.color("accent")
	var surface := _ui_color("button", theme_res.color("surface"))
	var outline := _ui_color("rule", theme_res.color("outline"))
	var ink := _ui_color("ink", theme_res.overlay_ink())
	button.add_theme_font_override("font", theme_res.bold_font())
	button.add_theme_font_size_override("font_size", 13)
	var normal := StyleBoxFlat.new()
	normal.bg_color = surface
	normal.border_color = outline
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(int(theme_res.style("Inspector", "corner", 2)))
	normal.content_margin_left = 11
	normal.content_margin_right = 11
	normal.content_margin_top = 5
	normal.content_margin_bottom = 6
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = accent
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(accent, 0.22)
	pressed.border_color = accent
	button.add_theme_color_override("font_color", ink)
	button.add_theme_color_override("font_hover_color", ink)
	button.add_theme_color_override("font_pressed_color", _ui_color("pressed_ink", accent.lightened(0.25)))
	match role:
		"thumb":
			normal.bg_color = _ui_color("thumb", theme_res.color("bg").lerp(surface, 0.6))
			normal.set_content_margin_all(4)
			hover.set_content_margin_all(4)
			pressed.set_content_margin_all(4)
			pressed.set_border_width_all(2)
			pressed.bg_color = Color(accent, 0.12)
		"segment":
			normal.set_corner_radius_all(0)
			hover.set_corner_radius_all(0)
			pressed.set_corner_radius_all(0)
			pressed.bg_color = Color(accent, 0.3)
			button.add_theme_font_size_override("font_size", 13)
		"step":
			normal.content_margin_left = 9
			normal.content_margin_right = 9
			hover.content_margin_left = 9
			hover.content_margin_right = 9
			pressed.content_margin_left = 9
			pressed.content_margin_right = 9
			button.add_theme_font_size_override("font_size", 15)
		"quiet":
			normal.bg_color = Color(0, 0, 0, 0)
			normal.border_color = Color(outline, 0.0)
			button.add_theme_color_override("font_color", _ui_color("muted", theme_res.color("muted")))
		"danger":
			button.add_theme_color_override("font_color", _ui_color("danger_ink", theme_res.color("danger").lightened(0.35)))
			hover.border_color = theme_res.color("danger")
		"primary":
			normal.bg_color = Color(accent, 0.9)
			normal.border_color = accent.lightened(0.2)
			hover.bg_color = accent.lightened(0.1)
			button.add_theme_color_override("font_color", _ui_color("on_accent", theme_res.color("bg")))
			button.add_theme_color_override("font_hover_color", _ui_color("on_accent", theme_res.color("bg")))
	for box in [normal, hover, pressed]: _cut(box as StyleBoxFlat, 0.45)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## Inspector "chamfer" (pixels): cut the top-left and bottom-right corners at 45 degrees
## instead of rounding them (the sci-fi deck's frame shape). share scales it for small boxes.
func _cut(box: StyleBoxFlat, share: float) -> void:
	var chamfer := int(_theme.style("Inspector", "chamfer", 0)) if _theme != null else 0
	if chamfer <= 0: return
	var cut := maxi(2, roundi(chamfer * share))
	box.corner_detail = 1
	box.set_corner_radius_all(0)
	box.corner_radius_top_left = cut
	box.corner_radius_bottom_right = cut


func _style_swatch(swatch: Button, theme_res: OpenUIWorldTheme) -> void:
	var value := str(swatch.get_meta("swatch", ""))
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color.from_string(value, Color(0, 0, 0, 0)) if not value.is_empty() else _ui_color("panel", theme_res.color("bg"))
	fill.border_color = _ui_color("rule", theme_res.color("outline"))
	fill.set_border_width_all(1)
	fill.set_corner_radius_all(15)
	var selected := fill.duplicate() as StyleBoxFlat
	selected.border_color = _ui_color("ink", theme_res.overlay_ink())
	selected.set_border_width_all(3)
	swatch.add_theme_stylebox_override("normal", fill)
	swatch.add_theme_stylebox_override("hover", selected)
	swatch.add_theme_stylebox_override("pressed", selected)
	swatch.add_theme_stylebox_override("hover_pressed", selected)
	swatch.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	swatch.add_theme_font_override("font", theme_res.bold_font())
	swatch.add_theme_color_override("font_color", _ui_color("muted", theme_res.color("muted")))


func _style_slider(slider: HSlider, theme_res: OpenUIWorldTheme) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = _ui_color("track", theme_res.color("bg").darkened(0.3))
	track.border_color = _ui_color("rule", theme_res.color("outline"))
	track.set_border_width_all(1)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := StyleBoxFlat.new()
	fill.bg_color = theme_res.color("accent")
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	var knob := _disc(16, _ui_color("knob", theme_res.overlay_ink()), theme_res.color("accent"))
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_highlight", knob)


static func _disc(size: int, fill: Color, ring: Color) -> ImageTexture:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := (size - 1) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x - c, y - c).length()
			var a := clampf(c + 0.5 - d, 0.0, 1.0)
			var color := ring if d > c - 2.5 else fill
			image.set_pixel(x, y, Color(color, a))
	return ImageTexture.create_from_image(image)


## A colour for the panel from theme.part_styles.Inspector (panel, ink, muted, rule, code, string,
## button, thumb, track, knob, on_accent, danger_ink, pressed_ink, shadow), else the default.
func _ui_color(key: String, fallback: Color) -> Color:
	var value: Variant = _theme.style("Inspector", key, fallback) if _theme != null else fallback
	return value if value is Color else fallback


func _label(label: Label, font: Font, size: int, color: Color) -> void:
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)


func _hex(name: String) -> String:
	return _theme.color(name).to_html(false) if _theme != null else "ffffff"


func _swatch_hex(entry: String) -> String:
	if entry.is_empty(): return ""
	if entry.begins_with("#"): return entry
	return "#" + (_theme.color(entry).to_html(false) if _theme != null else "ffffff")


static func _caps(text: String) -> String:
	var spaced := ""
	for c in text.to_upper(): spaced += c + " " if c != " " else "  "
	return spaced.strip_edges()


static func _short_key(key: String) -> String:
	var parts := key.split("_")
	return parts[parts.size() - 1] if parts.size() > 1 else key


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
