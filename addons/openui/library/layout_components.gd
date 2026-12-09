class_name OpenUILayoutComponents
extends RefCounted


class CarouselControl:
	extends ScrollContainer
	var row := HBoxContainer.new()
	func _init() -> void:
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO; vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		row.name = "Content"; add_child(row)


class PopoverControl:
	extends VBoxContainer
	var trigger := Button.new()
	var panel := PanelContainer.new()
	var content := VBoxContainer.new()
	func _init() -> void:
		trigger.name = "Trigger"; add_child(trigger); panel.name = "Panel"; panel.visible = false; add_child(panel); content.name = "Content"; panel.add_child(content)
		trigger.pressed.connect(func() -> void: panel.visible = not panel.visible)


## Equal columns that share the width; with min_child_width the column count drops when the grid is narrow.
class GridControl:
	extends GridContainer
	var max_columns := 2
	var min_child_width := 0.0
	func _init() -> void:
		child_entered_tree.connect(func(child: Node) -> void:
			if child is Control: (child as Control).size_flags_horizontal |= Control.SIZE_EXPAND_FILL)
		resized.connect(fit_columns)
	func fit_columns() -> void:
		var next := max_columns
		if min_child_width > 0.0:
			var gap := float(get_theme_constant("h_separation"))
			next = clampi(int((size.x + gap) / (min_child_width + gap)), 1, max_columns)
		if next != columns: columns = next


## A Row whose panel children (cards, boxes) share the width instead of shrinking to their content.
class RowControl:
	extends HBoxContainer
	func _init() -> void:
		child_entered_tree.connect(func(child: Node) -> void:
			if child is PanelContainer: (child as Control).size_flags_horizontal |= Control.SIZE_EXPAND_FILL)


const MAX_GAP := 24


static func supports(type_name: String) -> bool:
	return ["Col", "Row", "Box", "Grid", "Card", "Carousel", "Popover", "Divider", "Spacer", "List", "ListItem", "Form", "Stack"].has(type_name)


static func create(type_name: String) -> Control:
	match type_name:
		"Col", "List", "Form", "Stack": return VBoxContainer.new()
		"Row": return RowControl.new()
		"Box": return BoxContainer.new()
		"Grid": return GridControl.new()
		"Carousel": return CarouselControl.new()
		"Popover": return PopoverControl.new()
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
	# gap is a spacing step (x palette.gap px); models often send pixel-sized values, so cap the result.
	var gap_value := mini(int(float(props.get("gap", 2)) * palette.gap), MAX_GAP)
	if control is BoxContainer: control.add_theme_constant_override("separation", gap_value)
	if type_name == "Box" and control is BoxContainer:
		(control as BoxContainer).vertical = str(props.get("direction", "col")) != "row"
	if type_name == "Grid":
		var grid := control as GridControl
		grid.max_columns = clampi(int(props.get("columns", 2)), 1, 12)
		grid.min_child_width = float(props.get("minChildWidth", 0)) if props.get("minChildWidth") is int or props.get("minChildWidth") is float else 0.0
		grid.add_theme_constant_override("h_separation", gap_value)
		grid.add_theme_constant_override("v_separation", gap_value)
		grid.fit_columns()
	if type_name == "Card":
		control.add_theme_stylebox_override("panel", palette.panel(str(props.get("variant", "outline")) == "soft"))
	if type_name == "Carousel":
		(control as CarouselControl).row.add_theme_constant_override("separation", gap_value)
		control.custom_minimum_size.y = 120
	if type_name == "Popover":
		var popover := control as PopoverControl; popover.trigger.text = str(props.get("trigger", "Open")) if props.get("trigger") is String else "Open"
		popover.panel.add_theme_stylebox_override("panel", palette.panel(true))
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
	if type_name == "Carousel": return (control as CarouselControl).row
	if type_name == "Popover": return (control as PopoverControl).content
	return control
