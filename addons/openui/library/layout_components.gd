class_name OpenUILayoutComponents
extends RefCounted


static func supports(type_name: String) -> bool:
	return ["Col", "Row", "Box", "Grid", "Card", "Divider", "Spacer", "List", "ListItem", "Form", "Stack"].has(type_name)


static func create(type_name: String) -> Control:
	match type_name:
		"Col", "List", "Form", "Stack": return VBoxContainer.new()
		"Row": return HBoxContainer.new()
		"Box": return BoxContainer.new()
		"Grid": return GridContainer.new()
		"Card":
			var panel := PanelContainer.new()
			var content := VBoxContainer.new()
			content.name = "Content"
			panel.add_child(content)
			return panel
		"ListItem":
			var item := VBoxContainer.new()
			var title := Label.new()
			title.name = "Title"
			item.add_child(title)
			var description := Label.new()
			description.name = "Description"
			description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			item.add_child(description)
			return item
		"Divider": return HSeparator.new()
		"Spacer":
			var spacer := Control.new()
			spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			return spacer
	return VBoxContainer.new()


static func update(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	var gap_value := int(float(props.get("gap", 2)) * palette.gap)
	if control is BoxContainer: control.add_theme_constant_override("separation", gap_value)
	if type_name == "Box" and control is BoxContainer:
		(control as BoxContainer).vertical = str(props.get("direction", "col")) != "row"
	if type_name == "Grid": (control as GridContainer).columns = clampi(int(props.get("columns", 2)), 1, 12)
	if type_name == "Card":
		control.add_theme_stylebox_override("panel", palette.panel(str(props.get("variant", "outline")) == "soft"))
	if type_name == "ListItem":
		var marker := str(props.get("marker", ""))
		var title := str(props.get("title", ""))
		(control.get_node("Title") as Label).text = (marker + "  " if not marker.is_empty() else "") + title
		var description := control.get_node("Description") as Label
		description.text = str(props.get("description", ""))
		description.visible = not description.text.is_empty()
		description.add_theme_color_override("font_color", palette.muted)
	if type_name == "Spacer": control.size_flags_horizontal = Control.SIZE_EXPAND_FILL


static func content(control: Control, type_name: String) -> Control:
	if type_name == "Card": return control.get_node("Content") as Control
	return control
