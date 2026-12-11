class_name OpenUILayoutComponents
extends RefCounted

const FLEX_CONTAINER_SCRIPT := preload("res://addons/openui/library/flex_container.gd")

class CarouselControl:
	extends ScrollContainer
	var row := HBoxContainer.new()
	var item_width := 240.0
	var idle_time := 0.0
	var last_scroll := 0
	func _init() -> void:
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO; vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		row.name = "Content"; add_child(row); set_process(true)
		row.resized.connect(_fit_items)
	func _fit_items() -> void:
		for child in row.get_children():
			if child is Control: (child as Control).custom_minimum_size.x = item_width
	func _process(delta: float) -> void:
		if scroll_horizontal != last_scroll: last_scroll = scroll_horizontal; idle_time = 0.0; return
		if idle_time < 0.2: idle_time += delta; return
		var spacing := item_width + float(row.get_theme_constant("separation")); if spacing <= 0 or row.get_child_count() == 0: return
		var target := int(round(float(scroll_horizontal) / spacing) * spacing)
		if abs(target - scroll_horizontal) > 1: create_tween().tween_property(self, "scroll_horizontal", target, 0.12)
		idle_time = -100.0


class PopoverControl:
	extends VBoxContainer
	var trigger := Button.new()
	var panel := PanelContainer.new()
	var content := VBoxContainer.new()
	func _init() -> void:
		trigger.name = "Trigger"; add_child(trigger); panel.name = "Panel"; panel.visible = false; add_child(panel); content.name = "Content"; panel.add_child(content)
		panel.set_as_top_level(true)
		trigger.pressed.connect(func() -> void:
			panel.visible = not panel.visible
			if panel.visible: panel.global_position = trigger.global_position + Vector2(0, trigger.size.y + 4)
		)


class ListControl:
	extends VBoxContainer
	var raw_items: Array = []
	var marker := "bullet"
	var timeline := false
	func rebuild_raw_items() -> void:
		for child in get_children():
			if not child.has_meta("openui_managed"): child.free()
		var number := 1
		for item in raw_items:
			if item is Dictionary: continue
			var label := Label.new(); label.name = "OpenUIRaw%d" % number
			label.text = ("%d.  " % number if marker == "number" else "•  " if marker == "bullet" else "") + str(item)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(label); number += 1
		queue_sort(); queue_redraw()
	func _draw() -> void:
		if timeline:
			var x := 8.0; draw_line(Vector2(x, 12), Vector2(x, maxf(12, size.y - 12)), Color("6d7480"), 2.0, true)
			for child in get_children():
				if child is Control and child.visible: draw_circle(Vector2(x, child.position.y + 12), 4.0, Color("d7ad58"))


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


const MAX_GAP := 24


static func supports(type_name: String) -> bool:
	return ["Col", "Row", "Box", "Grid", "Card", "Carousel", "Popover", "Divider", "Spacer", "List", "ListItem", "Form", "Stack"].has(type_name)


static func create(type_name: String) -> Control:
	match type_name:
		"Col", "Form", "Stack":
			var column := FLEX_CONTAINER_SCRIPT.new(); column.vertical = true; return column
		"List": return ListControl.new()
		"Row":
			var row := FLEX_CONTAINER_SCRIPT.new(); row.vertical = false; return row
		"Box": return FLEX_CONTAINER_SCRIPT.new()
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
	if control.get_script() == FLEX_CONTAINER_SCRIPT:
		var flex := control
		flex.separation = gap_value
		flex.vertical = type_name != "Row" and str(props.get("direction", "col")) != "row"
		flex.wrap = bool(props.get("wrap", false))
		flex.align = str(props.get("align", "stretch"))
		flex.justify = str(props.get("justify", "start"))
		flex.padding = float(props.get("padding", 0)) * palette.gap if props.has("padding") else 0.0
		flex.stylebox = null
		if type_name == "Box" and props.has("background"):
			var fill := palette.color(props.get("background"), palette.surface)
			var box := palette._box(fill, palette.radius, int(flex.padding))
			if bool(props.get("border", false)):
				box.set_border_width_all(1); box.border_color = palette.faint
			flex.stylebox = box
		flex.queue_sort(); flex.queue_redraw()
	if type_name == "Grid":
		var grid := control as GridControl
		grid.max_columns = clampi(int(props.get("columns", 2)), 1, 12)
		grid.min_child_width = float(props.get("minChildWidth", 0)) if props.get("minChildWidth") is int or props.get("minChildWidth") is float else 0.0
		grid.add_theme_constant_override("h_separation", gap_value)
		grid.add_theme_constant_override("v_separation", gap_value)
		grid.fit_columns()
	if type_name == "Card":
		var card_box := palette.card_box(str(props.get("variant", "outline")) == "soft")
		var card_padding := int(float(props.get("padding", 0)) * palette.gap)
		if card_padding > 0:
			card_box.content_margin_left = card_padding; card_box.content_margin_right = card_padding; card_box.content_margin_top = card_padding; card_box.content_margin_bottom = card_padding
		control.add_theme_stylebox_override("panel", card_box)
	if type_name == "List":
		var list := control as ListControl; list.raw_items = props.get("items", []); list.marker = str(props.get("marker", "bullet")); list.timeline = bool(props.get("timeline", false)); list.rebuild_raw_items()
	if type_name == "Carousel":
		var carousel := control as CarouselControl
		carousel.row.add_theme_constant_override("separation", gap_value)
		carousel.item_width = float(props.get("itemWidth", 240))
		carousel._fit_items()
		control.custom_minimum_size.y = 120
	if type_name == "Popover":
		var popover := control as PopoverControl; popover.trigger.text = str(props.get("trigger", "Open")) if props.get("trigger") is String else "Open"
		popover.panel.add_theme_stylebox_override("panel", palette.panel(true)); popover.panel.custom_minimum_size = Vector2(220, 0)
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
