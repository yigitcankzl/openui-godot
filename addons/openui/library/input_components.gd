class_name OpenUIInputComponents
extends RefCounted


static func supports(type_name: String) -> bool:
	return ["Button", "IconButton", "Input", "TextArea", "Select", "Checkbox", "Slider", "ColorField"].has(type_name)


static func create(type_name: String) -> Control:
	match type_name:
		"Button", "IconButton": return Button.new()
		"Checkbox": return CheckBox.new()
		"Input": return _field(LineEdit.new())
		"TextArea": return _field(TextEdit.new())
		"Select": return _field(OptionButton.new())
		"Slider": return _field(HSlider.new())
		"ColorField":
			var picker := ColorPickerButton.new()
			picker.custom_minimum_size.y = 32
			picker.edit_alpha = false
			return _field(picker)
	return Control.new()


static func update(control: Control, type_name: String, props: Dictionary, _palette: OpenUITheme) -> void:
	match type_name:
		"Button":
			var button := control as Button
			button.text = str(props.get("label", "Button")); button.icon = _icon(str(props.get("icon", ""))); button.disabled = _boolean(props.get("disabled"), false)
			_apply_button_variant(button, props, _palette)
			control.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _boolean(props.get("block"), false) else Control.SIZE_SHRINK_BEGIN
		"IconButton":
			var icon_button := control as Button
			icon_button.text = ""; icon_button.icon = _icon(str(props.get("icon", "")))
			icon_button.tooltip_text = str(props.get("label", props.get("icon", ""))); icon_button.custom_minimum_size = Vector2(40, 40)
			_apply_button_variant(icon_button, props, _palette)
		"Checkbox":
			var check := control as CheckBox; var check_label := check.get_node_or_null("OpenUILabel") as Label
			if check_label == null:
				check_label = Label.new(); check_label.name = "OpenUILabel"; check_label.mouse_filter = Control.MOUSE_FILTER_IGNORE; check.add_child(check_label)
			check.text = ""; check_label.text = str(props.get("label", "")); check_label.position = Vector2(28, 2); check_label.size = Vector2(260, 28); check_label.add_theme_color_override("font_color", _palette.ink)
			check_label.add_theme_constant_override("outline_size", 0)
			if _boolean(props.get("lineThrough"), false) and _boolean(props.get("checked"), false): check_label.text = "̶" + check_label.text
			check.button_pressed = _boolean(props.get("checked"), false); check.custom_minimum_size.x = maxf(80, check_label.get_theme_font("font").get_string_size(check_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 34)
		"Input":
			_update_label(control, props)
			var input := field(control) as LineEdit
			input.placeholder_text = str(props.get("placeholder", ""))
			input.text = str(props.get("value", ""))
		"TextArea":
			_update_label(control, props)
			var area := field(control) as TextEdit
			area.placeholder_text = str(props.get("placeholder", ""))
			area.text = str(props.get("value", ""))
			area.custom_minimum_size.y = clampf(_number(props.get("rows"), 3.0), 2.0, 20.0) * 24.0
		"Select":
			_update_label(control, props)
			var select := field(control) as OptionButton
			var wanted := str(props.get("value", ""))
			select.clear()
			for option in props.get("options", props.get("items", [])):
				var value := str(option.get("value", "")) if option is Dictionary else str(option)
				var label := str(option.get("label", value)) if option is Dictionary else value
				select.add_item(label)
				select.set_item_metadata(select.item_count - 1, value)
				if value == wanted: select.select(select.item_count - 1)
		"ColorField":
			_update_label(control, props)
			(field(control) as ColorPickerButton).color = Color.from_string(str(props.get("color", "#ffffff")), Color.WHITE)
		"Slider":
			_update_label(control, props)
			var slider := field(control) as HSlider
			slider.min_value = _number(props.get("min"), 0.0)
			slider.max_value = _number(props.get("max"), 100.0)
			slider.step = _number(props.get("step"), 1.0)
			slider.value = _number(props.get("value"), slider.min_value)
			var value_label := control.get_node_or_null("Value") as Label
			if value_label == null: value_label = Label.new(); value_label.name = "Value"; control.add_child(value_label)
			var shown_value := String.num(slider.value, 2).trim_suffix("0").trim_suffix("0").trim_suffix(".")
			value_label.text = "%s%s" % [shown_value, str(props.get("unit", ""))]
			var marks := control.get_node_or_null("Marks") as HBoxContainer
			if marks == null: marks = HBoxContainer.new(); marks.name = "Marks"; control.add_child(marks)
			for child in marks.get_children(): child.queue_free()
			for mark in props.get("marks", []):
				var mark_label := Label.new(); mark_label.text = str(mark.get("label", mark.get("value", ""))) if mark is Dictionary else str(mark); mark_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL; marks.add_child(mark_label)


static func _number(value: Variant, fallback: float) -> float:
	return float(value) if value is float or value is int or (value is String and str(value).is_valid_float()) else fallback


static func _boolean(value: Variant, fallback: bool) -> bool:
	return value if value is bool else fallback


static func _icon(name: String) -> Texture2D:
	var path := "res://addons/openui/icons/%s.svg" % name
	return load(path) as Texture2D if not name.is_empty() and ResourceLoader.exists(path) else null


static func _apply_button_variant(button: Button, props: Dictionary, palette: OpenUITheme) -> void:
	var color := palette.chart1
	match str(props.get("color", "primary")):
		"danger": color = palette.danger
		"success": color = palette.success
	var variant := str(props.get("variant", "solid"))
	for state in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, palette.button_box(state, color, variant))
	button.add_theme_color_override("font_color", palette.button_ink(color, variant))
	if palette.styles.has("button"):
		button.add_theme_stylebox_override("disabled", palette.button_box("disabled", color, variant))
		button.add_theme_stylebox_override("hover_pressed", palette.button_box("pressed", color, variant))
		button.add_theme_color_override("font_hover_color", palette.button_ink(color, variant, "hover"))
		button.add_theme_color_override("font_pressed_color", palette.button_ink(color, variant, "hover"))
		button.add_theme_color_override("font_disabled_color", palette.button_ink(color, variant, "disabled"))
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


static func field(control: Control) -> Control:
	return control.get_node("Field") as Control


static func _field(editor: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	var label := Label.new()
	label.name = "Label"
	box.add_child(label)
	editor.name = "Field"
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(editor)
	return box


static func _update_label(control: Control, props: Dictionary) -> void:
	var label := control.get_node("Label") as Label
	label.text = str(props.get("label", ""))
	label.visible = not label.text.is_empty()
