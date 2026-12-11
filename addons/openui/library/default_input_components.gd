class_name OpenUIDefaultInputs
extends RefCounted

## Forms and inputs of OpenUI's default (react-ui) library as native Godot Controls.
## Fields report through `bound_value(value)`: OpenUIView writes it to the field's `$binding`, or,
## without one, to the enclosing Form's state under the field's `name`. A field with a default
## (defaultValue, defaultChecked) writes it once the stream has ended, like upstream's form hydration.
## Rules are checked when a Form button is pressed; failures show under the field.

const TYPES := ["Form", "FormControl", "Input", "TextArea", "Select", "SelectItem", "DatePicker", "Slider", "CheckBoxGroup", "CheckBoxItem", "RadioGroup", "RadioItem", "SwitchGroup", "SwitchItem", "Chips", "ChipItem", "OptionCards", "OptionCard", "EditableTable"]
## Option components that only carry data for their group, like upstream's `component: () => null`.
const ITEM_TYPES := ["SelectItem", "CheckBoxItem", "RadioItem", "SwitchItem", "ChipItem", "OptionCard"]


## Base for every field: an error line under the editor, streaming lock and one-time default seeding.
class FieldControl:
	extends VBoxContainer
	signal bound_value(value: Variant)
	var error := Label.new()
	var streaming := false
	var user_value: Variant = null
	var has_user_value := false
	var default_value: Variant = null
	var seeded := false
	func _init(component_type: String) -> void:
		set_meta("openui_self_wired", true)
		set_meta("openui_component_type", component_type)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 6)
		error.name = "Error"; error.visible = false; error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		error.add_theme_font_size_override("font_size", 13)
	func finish_init() -> void:
		add_child(error)
	func set_actions_disabled(disabled: bool) -> void:
		streaming = disabled
		set_editable(not disabled)
		if not disabled and not seeded and default_value != null and not has_user_value and bound_props_value() == null:
			seeded = true
			_seed.call_deferred(default_value)
	func _seed(value: Variant) -> void:
		if is_instance_valid(self) and not has_user_value: bound_value.emit(value)
	func set_editable(_editable: bool) -> void:
		pass
	## The field's value: its bound value, else what the user chose, else the default.
	func current(props: Dictionary) -> Variant:
		var value: Variant = props.get("value")
		if value != null: return value
		if has_user_value: return user_value
		return default_value
	func bound_props_value() -> Variant:
		return get_meta("openui_bound_value") if has_meta("openui_bound_value") else null
	func commit(value: Variant) -> void:
		user_value = value
		has_user_value = true
		if error.visible: error.visible = false
		bound_value.emit(value)
	func show_validation(rule: String, rules: Dictionary) -> void:
		error.text = OpenUIDefaultInputs.message(rule, rules)
		error.visible = not rule.is_empty()


class InputControl:
	extends FieldControl
	var edit := LineEdit.new()
	func _init() -> void:
		super("Input")
		edit.name = "Field"; edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL; edit.custom_minimum_size.y = 38
		add_child(edit); finish_init()
		edit.text_changed.connect(func(text: String) -> void: commit(text))
	func set_editable(editable: bool) -> void: edit.editable = editable


class TextAreaControl:
	extends FieldControl
	var edit := TextEdit.new()
	func _init() -> void:
		super("TextArea")
		edit.name = "Field"; edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL; edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		add_child(edit); finish_init()
		edit.text_changed.connect(func() -> void: commit(edit.text))
	func set_editable(editable: bool) -> void: edit.editable = editable


class SelectControl:
	extends FieldControl
	var option := OptionButton.new()
	var items := Control.new()
	func _init() -> void:
		super("Select")
		option.name = "Field"; option.size_flags_horizontal = Control.SIZE_EXPAND_FILL; option.custom_minimum_size.y = 38
		add_child(option); finish_init()
		items.name = "Items"; items.visible = false; add_child(items)
		option.item_selected.connect(func(index: int) -> void:
			var value: Variant = option.get_item_metadata(index)
			if value != null: commit(value))
	func set_editable(editable: bool) -> void: option.disabled = not editable


class DateControl:
	extends FieldControl
	var pickers := HBoxContainer.new()
	var first := OpenUIAdvancedInputComponents.DatePickerControl.new()
	var second := OpenUIAdvancedInputComponents.DatePickerControl.new()
	var range_mode := false
	var range_value := {}
	func _init() -> void:
		super("DatePicker")
		pickers.name = "Pickers"; pickers.add_theme_constant_override("separation", 12); add_child(pickers); finish_init()
		for picker in [first, second]:
			picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL; pickers.add_child(picker)
		first.value_changed.connect(func(value: Variant) -> void:
			if range_mode: range_value["from"] = value; commit(range_value.duplicate())
			else: commit(value))
		second.value_changed.connect(func(value: Variant) -> void: range_value["to"] = value; commit(range_value.duplicate()))
	func set_editable(editable: bool) -> void:
		first.button.disabled = not editable; second.button.disabled = not editable


class SliderControl:
	extends FieldControl
	var caption := HBoxContainer.new()
	var title := Label.new()
	var shown := Label.new()
	var sliders: Array[HSlider] = []
	func _init() -> void:
		super("Slider")
		caption.name = "Caption"; add_child(caption)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; caption.add_child(title); caption.add_child(shown)
		for i in 2:
			var slider := HSlider.new(); slider.name = "Track%d" % i; slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL; slider.custom_minimum_size.y = 24
			add_child(slider); sliders.append(slider)
			slider.value_changed.connect(func(_value: float) -> void: _changed())
		finish_init()
	func _changed() -> void:
		var values: Array = [sliders[0].value]
		if sliders[1].visible: values.append(sliders[1].value)
		for i in values.size(): values[i] = OpenUIDefaultInputs.number_value(values[i])
		commit(values)
	func set_editable(editable: bool) -> void:
		for slider in sliders: slider.editable = editable


## CheckBoxGroup, RadioGroup and SwitchGroup: one row per item, built from the items' props.
class ChoiceGroupControl:
	extends FieldControl
	var rows := VBoxContainer.new()
	var items := Control.new()
	var kind := ""
	var group := ButtonGroup.new()
	var buttons: Array[Button] = []
	var names: Array[String] = []
	var aggregate := {}
	func _init(type_name: String) -> void:
		super(type_name)
		kind = type_name
		rows.name = "Rows"; rows.add_theme_constant_override("separation", 8); add_child(rows); finish_init()
		items.name = "Items"; items.visible = false; add_child(items)
	func ensure_rows(count: int) -> void:
		while buttons.size() < count:
			var row := VBoxContainer.new(); row.add_theme_constant_override("separation", 0); rows.add_child(row)
			var button: Button = CheckButton.new() if kind == "SwitchGroup" else CheckBox.new()
			if kind == "RadioGroup": button.button_group = group
			button.name = "Choice"; row.add_child(button)
			var indent := MarginContainer.new(); indent.name = "Indent"; indent.add_theme_constant_override("margin_left", 30); row.add_child(indent)
			var description := Label.new(); description.name = "Description"; description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; indent.add_child(description)
			var index := buttons.size()
			button.toggled.connect(func(on: bool) -> void: _toggled(index, on))
			buttons.append(button)
		for i in buttons.size(): buttons[i].get_parent().visible = i < count
	func _toggled(index: int, on: bool) -> void:
		if index >= names.size(): return
		if kind == "RadioGroup":
			if on: commit(names[index])
			return
		aggregate[names[index]] = on
		commit(aggregate.duplicate())
	func set_editable(editable: bool) -> void:
		for button in buttons: button.disabled = not editable


## Chips (pills) and OptionCards (cards): single or multiple selection stored under `name`.
class SelectionControl:
	extends FieldControl
	var flow: Container
	var items := Control.new()
	var kind := ""
	var multiple := true
	var values: Array[String] = []
	var selection: Array = []
	var tiles: Array[Button] = []
	func _init(type_name: String) -> void:
		super(type_name)
		kind = type_name
		if kind == "Chips": flow = HFlowContainer.new()
		else:
			var grid := OpenUILayoutComponents.GridControl.new(); grid.max_columns = 3; grid.min_child_width = 170.0; flow = grid
		flow.name = "Options"; flow.add_theme_constant_override("h_separation", 8); flow.add_theme_constant_override("v_separation", 8)
		add_child(flow); finish_init()
		items.name = "Items"; items.visible = false; add_child(items)
	func ensure_tiles(count: int) -> void:
		while tiles.size() < count:
			var tile := Button.new(); tile.toggle_mode = true; tile.focus_mode = Control.FOCUS_ALL
			var index := tiles.size()
			tile.pressed.connect(func() -> void: _pressed(index))
			if kind == "OptionCards":
				tile.custom_minimum_size = Vector2(160, 118); tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var box := VBoxContainer.new(); box.name = "Box"; box.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
				box.add_theme_constant_override("separation", 4); tile.add_child(box)
				var top := HBoxContainer.new(); top.name = "Top"; top.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.add_child(top)
				var picture := TextureRect.new(); picture.name = "Picture"; picture.custom_minimum_size = Vector2(28, 28); picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT; picture.mouse_filter = Control.MOUSE_FILTER_IGNORE; picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(picture)
				var check := TextureRect.new(); check.name = "Check"; check.texture = OpenUIDefaultComponents.icon_texture("circle-check"); check.custom_minimum_size = Vector2(18, 18); check.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; check.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				check.mouse_filter = Control.MOUSE_FILTER_IGNORE; check.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; top.add_child(check)
				var title := Label.new(); title.name = "Title"; title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; box.add_child(title)
				var subtitle := Label.new(); subtitle.name = "Subtitle"; subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; box.add_child(subtitle)
				box.minimum_size_changed.connect(func() -> void: tile.custom_minimum_size.y = maxf(96.0, box.get_combined_minimum_size().y + 28.0))
			flow.add_child(tile); tiles.append(tile)
		for i in tiles.size(): tiles[i].visible = i < count
	func _pressed(index: int) -> void:
		if streaming or index >= values.size(): return
		var value := values[index]
		if multiple:
			if selection.has(value): selection.erase(value)
			else: selection.append(value)
			commit(selection.duplicate())
		else:
			selection = [value]
			commit(value)
	func set_editable(editable: bool) -> void:
		for tile in tiles: tile.disabled = not editable or bool(tile.get_meta("item_disabled", false))


class EditableTableControl:
	extends VBoxContainer
	signal bound_value(value: Variant)
	signal run_action(plan: Variant, label: String)
	var scroll := ScrollContainer.new()
	var grid := GridContainer.new()
	var bar := HBoxContainer.new()
	var changes := Label.new()
	var reset := Button.new()
	var save := Button.new()
	var columns_data: Array = []
	var rows: Array = []
	var baseline: Array = []
	var signature := ""
	var streaming := false
	func _init() -> void:
		set_meta("openui_self_wired", true); set_meta("openui_component_type", "EditableTable")
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.name = "Scroll"; scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL; add_child(scroll)
		grid.name = "Grid"; grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL; grid.add_theme_constant_override("h_separation", 6); grid.add_theme_constant_override("v_separation", 6); scroll.add_child(grid)
		bar.name = "Changes"; add_child(bar)
		changes.size_flags_horizontal = Control.SIZE_EXPAND_FILL; bar.add_child(changes)
		reset.text = "Reset"; bar.add_child(reset); save.text = "Save Changes"; bar.add_child(save)
		reset.pressed.connect(_reset); save.pressed.connect(_save)
	func set_actions_disabled(disabled: bool) -> void:
		streaming = disabled
		for child in grid.get_children():
			if child is LineEdit: (child as LineEdit).editable = not disabled
			elif child is BaseButton: (child as BaseButton).disabled = disabled
		_update_bar()
	func changed_count() -> int:
		var count := 0
		for r in mini(rows.size(), baseline.size()):
			for c in rows[r].values.size():
				if c >= baseline[r].values.size() or str(rows[r].values[c]) != str(baseline[r].values[c]): count += 1
		return count
	func _update_bar() -> void:
		var count := changed_count()
		changes.text = "No unsaved changes" if count == 0 else "%d unsaved change%s" % [count, "" if count == 1 else "s"]
		reset.disabled = streaming or count == 0; save.disabled = streaming or count == 0
	func edit(row: int, column: int, value: Variant) -> void:
		if streaming or row >= rows.size(): return
		var values: Array = rows[row].values
		while values.size() <= column: values.append("")
		values[column] = value
		_update_bar()
	func _reset() -> void:
		rows = baseline.duplicate(true); signature = ""; rebuild(get_meta("openui_palette") as OpenUITheme)
	func _save() -> void:
		if streaming: return
		baseline = rows.duplicate(true)
		bound_value.emit(rows.duplicate(true))
		run_action.emit(null, "Save Changes")
		_update_bar()
	func rebuild(palette: OpenUITheme) -> void:
		for child in grid.get_children(): child.free()
		grid.columns = maxi(1, columns_data.size())
		for column in columns_data:
			var head := Label.new(); head.text = str(column.get("header", column.get("key", ""))) if column is Dictionary else str(column)
			head.add_theme_color_override("font_color", palette.muted); head.add_theme_font_override("font", OpenUIDefaultComponents.bold_font(palette)); grid.add_child(head)
			if column is Dictionary and column.get("width") is float: head.custom_minimum_size.x = float(column.width)
		for r in rows.size():
			for c in columns_data.size():
				var column: Dictionary = columns_data[c] if columns_data[c] is Dictionary else {}
				var values: Array = rows[r].values
				var value: Variant = values[c] if c < values.size() else ""
				grid.add_child(_editor(str(column.get("type", "text")), column, value, r, c, palette))
		_update_bar()
	func _editor(type: String, column: Dictionary, value: Variant, row: int, col: int, palette: OpenUITheme) -> Control:
		match type:
			"select":
				var option := OptionButton.new(); option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				for choice in column.get("options", []):
					var choice_value := str(choice.get("value", "")) if choice is Dictionary else str(choice)
					option.add_item(str(choice.get("label", choice_value)) if choice is Dictionary else choice_value); option.set_item_metadata(option.item_count - 1, choice_value)
					if choice_value == str(value): option.select(option.item_count - 1)
				option.item_selected.connect(func(index: int) -> void: edit(row, col, option.get_item_metadata(index)))
				return option
			"date-single":
				var picker := OpenUIAdvancedInputComponents.DatePickerControl.new(); picker.label.visible = false; OpenUIDefaultComponents._button_style(picker.button, "secondary", "normal", palette, palette.radius); picker.rebuild(OpenUIDefaultInputs._date_text(value))
				picker.value_changed.connect(func(next: Variant) -> void: picker.rebuild(str(next)); edit(row, col, next))
				return picker
		var line := LineEdit.new(); line.text = "" if value == null else OpenUIDefaultComponents.plain(value); line.size_flags_horizontal = Control.SIZE_EXPAND_FILL; line.custom_minimum_size.x = 120
		if type == "number": line.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if type == "url": line.add_theme_color_override("font_color", palette.info)
		line.text_changed.connect(func(text: String) -> void:
			var next: Variant = text
			if type == "number" and text.is_valid_float(): next = OpenUIDefaultInputs.number_value(text.to_float())
			edit(row, col, next))
		return line


static func supports(type_name: String) -> bool:
	return TYPES.has(type_name)


static func create(type_name: String) -> Control:
	match type_name:
		"Form":
			var form := VBoxContainer.new(); form.add_theme_constant_override("separation", 16); form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var fields := VBoxContainer.new(); fields.name = "Fields"; fields.add_theme_constant_override("separation", 14); form.add_child(fields)
			var buttons := VBoxContainer.new(); buttons.name = "Buttons"; form.add_child(buttons)
			return form
		"FormControl":
			var control := VBoxContainer.new(); control.add_theme_constant_override("separation", 6); control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var label := Label.new(); label.name = "Label"; label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; control.add_child(label)
			var input := VBoxContainer.new(); input.name = "Input"; control.add_child(input)
			var hint := Label.new(); hint.name = "Hint"; hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; control.add_child(hint)
			return control
		"Input": return InputControl.new()
		"TextArea": return TextAreaControl.new()
		"Select": return SelectControl.new()
		"DatePicker": return DateControl.new()
		"Slider": return SliderControl.new()
		"CheckBoxGroup", "RadioGroup", "SwitchGroup": return ChoiceGroupControl.new(type_name)
		"Chips", "OptionCards": return SelectionControl.new(type_name)
		"EditableTable": return EditableTableControl.new()
	return OpenUIDefaultComponents.DataItemControl.new()


static func content(control: Control, type_name: String) -> Control:
	match type_name:
		"Form": return control.get_node("Fields") as Control
		"FormControl": return control.get_node("Input") as Control
		"Select": return (control as SelectControl).items
		"CheckBoxGroup", "RadioGroup", "SwitchGroup": return (control as ChoiceGroupControl).items
		"Chips", "OptionCards": return (control as SelectionControl).items
	return control


static func slot_host(control: Control, type_name: String, slot: String) -> Control:
	if type_name == "Form" and slot.begins_with("buttons"): return control.get_node("Buttons") as Control
	return null


static func update(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	if control is FieldControl:
		var field := control as FieldControl
		field.error.add_theme_color_override("font_color", palette.danger)
		var raw: Dictionary = control.get_meta("openui_props", {})
		field.set_meta("openui_bound_value", props.get("value") if _is_bound(raw.get("value")) else null)
	match type_name:
		"Form": pass
		"FormControl":
			var label := control.get_node("Label") as Label
			label.text = OpenUIDefaultComponents.plain(props.get("label", "")); label.visible = not label.text.is_empty()
			label.add_theme_font_override("font", OpenUIDefaultComponents.bold_font(palette)); label.add_theme_font_size_override("font_size", 14)
			var hint := control.get_node("Hint") as Label
			hint.text = OpenUIDefaultComponents.plain(props.get("hint", "")); hint.visible = not hint.text.is_empty()
			hint.add_theme_color_override("font_color", palette.muted); hint.add_theme_font_size_override("font_size", 13)
		"Input":
			var input := control as InputControl
			var kind := str(props.get("type", "text"))
			input.edit.placeholder_text = OpenUIDefaultComponents.plain(props.get("placeholder", ""))
			input.edit.secret = kind == "password"
			input.edit.virtual_keyboard_type = {"email": LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS, "number": LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL, "url": LineEdit.KEYBOARD_TYPE_URL, "password": LineEdit.KEYBOARD_TYPE_PASSWORD}.get(kind, LineEdit.KEYBOARD_TYPE_DEFAULT)
			var value: Variant = input.current(props)
			var text := "" if value == null else OpenUIDefaultComponents.plain(value)
			# keep what the user typed when it means the same number ("3." while the state holds 3)
			var same_number := kind == "number" and input.edit.text.is_valid_float() and text.is_valid_float() and is_equal_approx(input.edit.text.to_float(), text.to_float())
			if input.edit.text != text and not same_number:
				var caret := input.edit.caret_column; input.edit.text = text; input.edit.caret_column = mini(caret, text.length())
		"TextArea":
			var area := control as TextAreaControl
			area.edit.placeholder_text = OpenUIDefaultComponents.plain(props.get("placeholder", ""))
			area.edit.custom_minimum_size.y = clampf(OpenUIDefaultComponents.number(props.get("rows"), 3.0), 2.0, 20.0) * 24.0 + 12.0
			var value: Variant = area.current(props)
			var text := "" if value == null else OpenUIDefaultComponents.plain(value)
			if area.edit.text != text: area.edit.text = text; area.edit.set_caret_column(text.length())
		"Select":
			var select := control as SelectControl
			var value: Variant = select.current(props)
			var wanted := "" if value == null else str(value)
			select.option.clear()
			var placeholder := OpenUIDefaultComponents.plain(props.get("placeholder", "")); if placeholder.is_empty(): placeholder = "Select…"
			select.option.add_item(placeholder); select.option.set_item_disabled(0, true); select.option.set_item_metadata(0, null)
			var chosen := 0
			for item in OpenUIDefaultComponents.item_props(props.get("items", [])):
				var item_value := str(item.get("value", ""))
				select.option.add_item(OpenUIDefaultComponents.plain(item.get("label", item_value))); select.option.set_item_metadata(select.option.item_count - 1, item_value)
				if item_value == wanted and not wanted.is_empty(): chosen = select.option.item_count - 1
			select.option.select(chosen)
			select.option.custom_minimum_size.y = {"small": 32, "large": 46}.get(str(props.get("size", "medium")), 38)
		"DatePicker":
			var date := control as DateControl
			for picker in [date.first, date.second]: OpenUIDefaultComponents._button_style(picker.button, "secondary", "normal", palette, palette.radius)
			date.range_mode = str(props.get("mode", "single")) == "range"
			var value: Variant = date.current(props)
			date.second.visible = date.range_mode
			if date.range_mode:
				date.range_value = value.duplicate() if value is Dictionary else {}
				date.first.label.text = "From"; date.second.label.text = "To"; date.first.label.visible = true; date.second.label.visible = true
				date.first.rebuild(_date_text(date.range_value.get("from"))); date.second.rebuild(_date_text(date.range_value.get("to")))
			else:
				date.first.label.visible = false
				date.first.rebuild(_date_text(value))
		"Slider":
			var slider := control as SliderControl
			var defaults: Array = props.get("defaultValue") if props.get("defaultValue") is Array else []
			slider.default_value = defaults.duplicate() if not defaults.is_empty() else null
			var value: Variant = slider.current(props)
			var values: Array = value if value is Array else ([value] if value is float or value is int else [])
			var minimum := OpenUIDefaultComponents.number(props.get("min"), 0.0); var maximum := OpenUIDefaultComponents.number(props.get("max"), 100.0)
			var step := OpenUIDefaultComponents.number(props.get("step"), 1.0 if str(props.get("variant", "continuous")) == "discrete" else (maximum - minimum) / 100.0)
			var ranged := values.size() > 1 or defaults.size() > 1
			for i in 2:
				var track := slider.sliders[i]
				track.visible = i == 0 or ranged
				track.set_block_signals(true)
				track.min_value = minimum; track.max_value = maximum; track.step = maxf(step, 0.0001)
				track.value = OpenUIDefaultComponents.number(values[i] if i < values.size() else (maximum if i == 1 else minimum), minimum)
				track.tick_count = clampi(int(round((maximum - minimum) / step)) + 1, 0, 21) if str(props.get("variant", "")) == "discrete" and step > 0.0 else 0
				track.ticks_on_borders = track.tick_count > 0
				track.set_block_signals(false)
			slider.title.text = OpenUIDefaultComponents.plain(props.get("label", "")); slider.title.add_theme_color_override("font_color", palette.muted)
			var shown: Array[String] = []
			for track in slider.sliders: if track.visible: shown.append(OpenUIDefaultComponents.plain(OpenUIDefaultInputs.number_value(track.value)))
			slider.shown.text = " – ".join(shown); slider.shown.add_theme_font_override("font", OpenUIDefaultComponents.bold_font(palette))
		"CheckBoxGroup", "SwitchGroup", "RadioGroup":
			_update_choices(control as ChoiceGroupControl, type_name, props, palette)
		"Chips", "OptionCards":
			_update_selection(control as SelectionControl, type_name, props, palette)
		"EditableTable":
			var table := control as EditableTableControl
			table.set_meta("openui_palette", palette)
			# upstream stores the edited rows as a form field named after the table, in a form of that name
			var table_name := OpenUIDefaultComponents.plain(props.get("name", ""))
			if not table_name.is_empty(): table.set_meta("openui_form_name", table_name)
			var columns: Array = props.get("columns", []) if props.get("columns") is Array else []
			var data: Array = []
			for row in props.get("data", []) if props.get("data") is Array else []:
				if row is Dictionary: data.append({"id": str(row.get("id", "")), "values": (row.get("values", []) as Array).duplicate() if row.get("values") is Array else []})
			var next_signature := JSON.stringify([columns, data])
			if next_signature != table.signature:
				table.signature = next_signature; table.columns_data = columns; table.rows = data.duplicate(true); table.baseline = data.duplicate(true)
				table.rebuild(palette)
		_:
			OpenUIDefaultComponents.update_data_item(control, type_name, props, palette)


static func _update_choices(group: ChoiceGroupControl, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	var items := OpenUIDefaultComponents.item_props(props.get("items", []))
	group.ensure_rows(items.size())
	group.names.clear()
	var value: Variant = group.current(props)
	if type_name == "RadioGroup":
		group.default_value = props.get("defaultValue") if props.get("defaultValue") is String else null
		value = group.current(props)
	var defaults := {}
	for i in items.size():
		var item: Dictionary = items[i]
		var key := str(item.get("value", "")) if type_name == "RadioGroup" else str(item.get("name", ""))
		group.names.append(key)
		if type_name != "RadioGroup" and bool(item.get("defaultChecked", false)): defaults[key] = true
		var button := group.buttons[i]
		button.text = OpenUIDefaultComponents.plain(item.get("label", key))
		# plain rows: the theme's Button box would otherwise paint every CheckBox/CheckButton as a button
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var flat := StyleBoxFlat.new(); flat.bg_color = Color(palette.ink, 0.05) if state.begins_with("hover") else Color.TRANSPARENT
			flat.set_corner_radius_all(int(palette.radius)); flat.content_margin_left = 4; flat.content_margin_right = 4; flat.content_margin_top = 4; flat.content_margin_bottom = 4
			button.add_theme_stylebox_override(state, flat)
		for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]: button.add_theme_color_override(color_name, palette.ink)
		button.add_theme_color_override("font_disabled_color", palette.muted)
		if not (button is CheckButton):
			# Godot's stock unchecked icons are dark grey and vanish on a dark surface
			var round := group.kind == "RadioGroup"
			button.add_theme_icon_override("unchecked" if not round else "radio_unchecked", _mark_icon(palette.muted, round, false))
			button.add_theme_icon_override("checked" if not round else "radio_checked", _mark_icon(palette.chart1, round, true))
		var on := false
		if type_name == "RadioGroup": on = value != null and str(value) == key
		else:
			var stored: Variant = value.get(key) if value is Dictionary else null
			on = bool(stored) if stored != null else bool(item.get("defaultChecked", false))
		button.set_pressed_no_signal(on)
		var description := button.get_parent().get_node("Indent/Description") as Label
		description.text = OpenUIDefaultComponents.plain(item.get("description", "")); (description.get_parent() as Control).visible = not description.text.is_empty()
		description.add_theme_color_override("font_color", palette.muted); description.add_theme_font_size_override("font_size", 13)
	if type_name != "RadioGroup":
		group.aggregate = {}
		for key in group.names:
			var stored: Variant = value.get(key) if value is Dictionary else null
			group.aggregate[key] = bool(stored) if stored != null else defaults.has(key)
		group.default_value = group.aggregate.duplicate() if not defaults.is_empty() else null
	if type_name == "SwitchGroup":
		var variant := str(props.get("variant", "clear"))
		group.rows.add_theme_constant_override("separation", 10)
		group.remove_theme_stylebox_override("panel")
		if variant != "clear":
			var panel := group.get_node_or_null("Panel") as PanelContainer
			if panel == null:
				panel = PanelContainer.new(); panel.name = "Panel"; group.add_child(panel); group.move_child(panel, 0)
				group.rows.reparent(panel)
			panel.add_theme_stylebox_override("panel", OpenUIDefaultComponents.surface_box(palette, variant))


static func _update_selection(control: SelectionControl, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	var items := OpenUIDefaultComponents.item_props(props.get("items", []))
	control.multiple = str(props.get("type", "multiple")) != "single"
	var default: Variant = props.get("defaultValue")
	if default is String and not str(default).is_empty(): control.default_value = [default] if control.multiple else default
	elif default is Array and not (default as Array).is_empty(): control.default_value = default.duplicate() if control.multiple else str(default[0])
	else: control.default_value = null
	var value: Variant = control.current(props)
	control.selection = (value as Array).duplicate() if value is Array else ([str(value)] if value != null and not str(value).is_empty() else [])
	control.ensure_tiles(items.size())
	control.values.clear()
	for i in items.size():
		var item: Dictionary = items[i]
		var tile := control.tiles[i]
		var item_value := str(item.get("value", ""))
		control.values.append(item_value)
		var selected := control.selection.has(item_value)
		tile.set_pressed_no_signal(selected)
		tile.set_meta("item_disabled", bool(item.get("disabled", false)))
		tile.disabled = control.streaming or bool(item.get("disabled", false))
		var accent := palette.chart1
		if type_name == "Chips":
			tile.text = OpenUIDefaultComponents.plain(item.get("label", item_value))
			tile.icon = OpenUIDefaultComponents.nested_icon(item.get("icon"))
			tile.expand_icon = false; tile.add_theme_constant_override("icon_max_width", 16)
			for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
				var on: bool = state == "pressed" or state == "hover_pressed"
				var box := palette._outlined_box(Color(accent, 0.18) if on else palette.surface.lightened(0.04), accent if on else palette.faint, 999, 6, 1)
				box.content_margin_left = 12; box.content_margin_right = 12
				if state == "focus": box = palette._outlined_box(Color.TRANSPARENT, Color(accent, 0.6), 999, 6, 1)
				if state == "hover": box.border_color = palette.muted
				tile.add_theme_stylebox_override(state, box)
			for color_name in ["font_color", "font_hover_color", "font_focus_color"]: tile.add_theme_color_override(color_name, palette.ink)
			tile.add_theme_color_override("font_pressed_color", palette.ink); tile.add_theme_color_override("font_hover_pressed_color", palette.ink)
		else:
			var box := tile.get_node("Box") as VBoxContainer
			var title := box.get_node("Title") as Label; title.text = OpenUIDefaultComponents.plain(item.get("title", item_value)); title.add_theme_font_override("font", OpenUIDefaultComponents.bold_font(palette))
			var subtitle := box.get_node("Subtitle") as Label; subtitle.text = OpenUIDefaultComponents.plain(item.get("subtitle", "")); subtitle.visible = not subtitle.text.is_empty(); subtitle.add_theme_color_override("font_color", palette.muted); subtitle.add_theme_font_size_override("font_size", 13)
			var picture := box.get_node("Top/Picture") as TextureRect
			var top: Variant = item.get("topContent")
			picture.texture = null
			if top is Dictionary and str(top.get("type", "")) == "Image":
				picture.texture = OpenUIDefaultComponents.local_texture(str(top.props.get("src", ""))); picture.custom_minimum_size = Vector2(0, 64); picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			else:
				picture.texture = OpenUIDefaultComponents.nested_icon(top); picture.custom_minimum_size = Vector2(28, 28); picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
				picture.self_modulate = accent
			picture.visible = picture.texture != null
			var check := box.get_node("Top/Check") as TextureRect; check.self_modulate = accent if selected else Color(accent, 0.0)
			for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
				var on: bool = state == "pressed" or state == "hover_pressed"
				var card := palette._outlined_box(Color(accent, 0.12) if on else palette.surface.lightened(0.03), accent if on else (palette.muted if state == "hover" else palette.faint.darkened(0.1)), palette.radius, 12, 2 if on else 1)
				if state == "focus": card = palette._outlined_box(Color.TRANSPARENT, Color(accent, 0.5), palette.radius, 12, 1)
				tile.add_theme_stylebox_override(state, card)


static func _is_bound(value: Variant) -> bool:
	return value is Dictionary and value.has("$binding")


## A complete YYYY-MM-DD date or "" (a date still streaming in shows the empty picker).
static func _date_text(value: Variant) -> String:
	if value == null: return ""
	var text := str(value).substr(0, 10)
	var pattern := RegEx.create_from_string("^\\d{4}-\\d{2}-\\d{2}$")
	return text if pattern.search(text) != null else ""


## Integral floats print without ".0" so slider values read "40", not "40.0".
static func number_value(value: float) -> Variant:
	return int(value) if is_equal_approx(value, roundf(value)) and absf(value) < 1e15 else value


static func message(rule: String, rules: Dictionary) -> String:
	match rule:
		"": return ""
		"required": return "This field is required"
		"email": return "Enter a valid email address"
		"url": return "Enter a valid URL"
		"numeric": return "Enter a number"
		"minLength": return "Must be at least %s characters" % OpenUIDefaultComponents.plain(rules.get("minLength"))
		"maxLength": return "Must be at most %s characters" % OpenUIDefaultComponents.plain(rules.get("maxLength"))
		"min": return "Must be at least %s" % OpenUIDefaultComponents.plain(rules.get("min"))
		"max": return "Must be at most %s" % OpenUIDefaultComponents.plain(rules.get("max"))
		"pattern": return "Invalid format"
	return "Invalid value"


## 16 px outline (unchecked) or filled (checked) square/circle mark for check and radio rows.
static func _mark_icon(color: Color, round: bool, filled: bool) -> ImageTexture:
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var d := Vector2(x + 0.5 - 8.0, y + 0.5 - 8.0)
			var edge := d.length() if round else maxf(absf(d.x), absf(d.y))
			var on := edge <= 7.0 and (edge >= 5.5 or (filled and edge <= (3.5 if round else 7.0)))
			image.set_pixel(x, y, color if on else Color.TRANSPARENT)
	return ImageTexture.create_from_image(image)
