class_name OpenUIInputComponents
extends RefCounted


static func supports(type_name: String) -> bool:
	return ["Button", "IconButton", "Input", "TextArea", "Select", "Checkbox", "Slider"].has(type_name)


static func create(type_name: String) -> Control:
	match type_name:
		"Button", "IconButton": return Button.new()
		"Checkbox": return CheckBox.new()
		"Input": return _field(LineEdit.new())
		"TextArea": return _field(TextEdit.new())
		"Select": return _field(OptionButton.new())
		"Slider": return _field(HSlider.new())
	return Control.new()


static func update(control: Control, type_name: String, props: Dictionary, _palette: OpenUITheme) -> void:
	match type_name:
		"Button":
			(control as Button).text = str(props.get("label", "Button"))
			(control as Button).disabled = bool(props.get("disabled", false))
			control.size_flags_horizontal = Control.SIZE_EXPAND_FILL if bool(props.get("block", false)) else Control.SIZE_SHRINK_BEGIN
		"IconButton":
			(control as Button).text = str(props.get("label", props.get("icon", "Button")))
			(control as Button).tooltip_text = str(props.get("label", props.get("icon", "")))
		"Checkbox":
			(control as CheckBox).text = str(props.get("label", ""))
			(control as CheckBox).button_pressed = bool(props.get("checked", false))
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
			area.custom_minimum_size.y = clampf(float(props.get("rows", 3)), 2.0, 20.0) * 24.0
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
		"Slider":
			_update_label(control, props)
			var slider := field(control) as HSlider
			slider.min_value = float(props.get("min", 0))
			slider.max_value = float(props.get("max", 100))
			slider.step = float(props.get("step", 1))
			slider.value = float(props.get("value", 0))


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
