class_name OpenUIDefaultComponents
extends RefCounted

## OpenUI's default component library (@openuidev/react-ui `openuiLibrary`, spec in
## default.spec.json) rendered as native Godot Controls. This file holds layout, content, tables,
## buttons, data display and the card families; forms live in OpenUIDefaultInputs and charts in
## OpenUIDefaultCharts. OpenUIComponentRegistry dispatches here when its spec id is "openui-default".
##
## Composite components follow upstream's data flow: a parent reads its option/series children from
## its own props (Select items, chart Series, Steps items) and those children render nothing inside
## the parent; components that hold other components (TabItem content, Form fields, table cells)
## get real child Controls placed by OpenUIView through content() and slot_host().

const GAPS := {"none": 0, "xs": 4, "s": 8, "m": 12, "l": 16, "xl": 24, "2xl": 32}
const OWN_TYPES := ["Stack", "Tabs", "TabItem", "Accordion", "AccordionItem", "Steps", "StepsItem", "Carousel", "Separator", "Modal",
	"Card", "CardHeader", "TextContent", "MarkDownRenderer", "Callout", "TextCallout", "Image", "ImageBlock", "ImageGallery", "CodeBlock", "InlineHeader",
	"Table", "Col", "Label", "Button", "Buttons", "IconButton", "TagBlock", "Tag", "Icon", "EntityList", "ListBlock", "ListItem",
	"Text", "BoldText", "IconText", "ImageText", "ImageTextLarge", "MetricIndicatorInline", "MetricIndicatorWithStrikethrough",
	"SnippetCardItem", "SnippetCardBlock", "OverviewCardItem", "OverviewCardBlock", "ContextCardItem", "ContextCardBlock",
	"CompositeCardItem", "CompositeCardBlock", "VisualCardItem", "VisualCardBlock"]
const ROUTED := ["Form", "Col", "Carousel", "CompositeCardItem", "VisualCardItem"]
const CATEGORY_ICONS := {"accessibility": "accessibility", "account": "user", "animals": "cat", "arrows": "arrow-right", "brands": "box", "buildings": "building",
	"charts": "chart-line", "communication": "message-square", "connectivity": "wifi", "cursors": "mouse-pointer", "design": "palette", "development": "code",
	"devices": "smartphone", "emoji": "smile", "files": "file", "finance": "dollar-sign", "food-beverage": "cooking-pot", "gaming": "gamepad", "home": "house",
	"layout": "layout", "mail": "mail", "math": "calculator", "medical": "heart-pulse", "multimedia": "music", "nature": "tree-pine", "navigation": "map-pin",
	"notifications": "bell", "people": "users", "photography": "camera", "science": "microscope", "seasons": "sun", "security": "shield", "shapes": "circle",
	"shopping": "shopping-cart", "social": "share-2", "sports": "trophy", "sustainability": "leaf", "text": "type", "time": "clock", "tools": "wrench",
	"transportation": "car", "travel": "plane", "weather": "cloud"}

static var _bold_cache: Dictionary = {}
static var _tabular_cache: Dictionary = {}


# ================================================================== shared controls

## A component that only carries data for its parent (SelectItem, Series, StepsItem, ...). Inside its
## parent it sits in a hidden holder; on its own it shows a one-line summary instead of nothing.
class DataItemControl:
	extends HBoxContainer
	var summary := Label.new()
	func _init() -> void:
		summary.name = "Summary"; summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL; add_child(summary)


## Draws a hairline, horizontal or vertical.
class SeparatorControl:
	extends Control
	var vertical := false
	var color := Color(1, 1, 1, 0.2)
	func _draw() -> void:
		if vertical: draw_line(Vector2(size.x * 0.5, 0), Vector2(size.x * 0.5, size.y), color, 1.0)
		else: draw_line(Vector2(0, size.y * 0.5), Vector2(size.x, size.y * 0.5), color, 1.0)


## Icon by lucide name with the category fallback of upstream's IconWrapper.
class IconView:
	extends CenterContainer
	var picture := TextureRect.new()
	func _init() -> void:
		picture.name = "Picture"; picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; picture.custom_minimum_size = Vector2(20, 20); add_child(picture)


class TabsControl:
	extends VBoxContainer
	var bar := HBoxContainer.new()
	var pages := VBoxContainer.new()
	var active := ""
	var interacted := false
	var streaming := false
	var sizes := {}
	var values: Array[String] = []
	var palette := OpenUITheme.new()
	func _init() -> void:
		set_meta("openui_self_wired", true); size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 10)
		var scroll := ScrollContainer.new(); scroll.name = "BarScroll"; scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER; add_child(scroll)
		bar.name = "Bar"; bar.add_theme_constant_override("separation", 2); scroll.add_child(bar)
		pages.name = "Pages"; pages.add_theme_constant_override("separation", 0); add_child(pages)
	func set_actions_disabled(disabled: bool) -> void: streaming = disabled
	func apply(props: Dictionary, colors: OpenUITheme) -> void:
		palette = colors
		var items: Array[Dictionary] = []
		for item in OpenUIDefaultComponents.item_props(props.get("items", [])):
			if item.get("value") != null: items.append(item)
		values.clear()
		var grown := ""
		var baseline := not sizes.is_empty()
		var next_sizes := {}
		for item in items:
			var value := OpenUIDefaultComponents.plain(item.value); values.append(value)
			var size_now := JSON.stringify(item.get("content", [])).length()
			next_sizes[value] = size_now
			if size_now > int(sizes.get(value, 0)): grown = value
		sizes = next_sizes
		if active.is_empty() or not values.has(active): active = values[0] if not values.is_empty() else ""
		# follow the tab the model is writing into while it streams, until the user picks one
		if baseline and streaming and not interacted and not grown.is_empty(): active = grown
		while bar.get_child_count() < items.size():
			var tab := Button.new(); tab.toggle_mode = true; tab.focus_mode = Control.FOCUS_ALL; bar.add_child(tab)
			var index := bar.get_child_count() - 1
			tab.pressed.connect(func() -> void: select(index))
		for i in bar.get_child_count():
			var tab := bar.get_child(i) as Button
			tab.visible = i < items.size()
			if i < items.size(): tab.text = OpenUIDefaultComponents.plain(items[i].get("trigger", values[i]))
		refresh()
	func select(index: int) -> void:
		if index >= values.size(): return
		interacted = true; active = values[index]; refresh()
	func refresh() -> void:
		for i in bar.get_child_count():
			var tab := bar.get_child(i) as Button
			var on := i < values.size() and values[i] == active
			tab.set_pressed_no_signal(on)
			for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
				var box := StyleBoxFlat.new(); box.bg_color = Color(palette.ink, 0.06) if state == "hover" else Color.TRANSPARENT
				box.content_margin_left = 14; box.content_margin_right = 14; box.content_margin_top = 8; box.content_margin_bottom = 8
				box.border_width_bottom = 2; box.border_color = palette.chart1 if on else Color(palette.faint, 0.35)
				if state == "focus": box.border_color = Color(palette.chart1, 0.5) if not on else palette.chart1
				tab.add_theme_stylebox_override(state, box)
			var ink := palette.ink if on else palette.muted
			for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]: tab.add_theme_color_override(color_name, ink)
		for child in pages.get_children():
			if child is TabItemControl: (child as TabItemControl).set_open((child as TabItemControl).value == active)


class TabItemControl:
	extends VBoxContainer
	var value := ""
	var body := VBoxContainer.new()
	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.name = "Content"; body.add_theme_constant_override("separation", 12); body.size_flags_horizontal = Control.SIZE_EXPAND_FILL; add_child(body)
	func set_open(open: bool) -> void: body.visible = open
	func tabs() -> TabsControl:
		var parent := get_parent()
		return parent.get_parent() as TabsControl if parent != null else null


class AccordionControl:
	extends PanelContainer
	var list := VBoxContainer.new()
	var open_value := ""
	var interacted := false
	var previous_count := -1
	var auto_index := -1
	var values: Array[String] = []
	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.name = "Items"; list.add_theme_constant_override("separation", 0); add_child(list)
	func apply(props: Dictionary) -> void:
		values.clear()
		for item in OpenUIDefaultComponents.item_props(props.get("items", [])): values.append(OpenUIDefaultComponents.plain(item.get("value", "")))
		# open the first item, then each new item as it streams in, until the user takes over
		if not interacted:
			if previous_count < 0:
				if not values.is_empty(): auto_index = 0
			elif values.size() > previous_count: auto_index = values.size() - 1
			if auto_index >= 0 and auto_index < values.size(): open_value = values[auto_index]
		previous_count = values.size()
		refresh()
	func toggle(value: String) -> void:
		interacted = true
		open_value = "" if open_value == value else value
		refresh()
	func refresh() -> void:
		var shown := 0
		for child in list.get_children():
			if child is AccordionItemControl:
				var item := child as AccordionItemControl
				item.set_open(not open_value.is_empty() and item.value == open_value)
				item.rule.visible = shown > 0; if item.visible: shown += 1


class AccordionItemControl:
	extends VBoxContainer
	var value := ""
	var rule := SeparatorControl.new()
	var header := Button.new()
	var margin := MarginContainer.new()
	var body := VBoxContainer.new()
	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL; add_theme_constant_override("separation", 0)
		rule.custom_minimum_size.y = 1; add_child(rule)
		header.name = "Trigger"; header.alignment = HORIZONTAL_ALIGNMENT_LEFT; header.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT; header.expand_icon = false; header.custom_minimum_size.y = 44; add_child(header)
		header.pressed.connect(func() -> void:
			var accordion := accordion_control()
			if accordion != null: accordion.toggle(value))
		margin.name = "Panel"; for side in ["margin_left", "margin_right", "margin_bottom"]: margin.add_theme_constant_override(side, 14)
		add_child(margin)
		body.name = "Content"; body.add_theme_constant_override("separation", 12); margin.add_child(body)
	func accordion_control() -> AccordionControl:
		var parent := get_parent()
		return parent.get_parent() as AccordionControl if parent != null else null
	func set_open(open: bool) -> void:
		margin.visible = open
		header.icon = OpenUIDefaultComponents.icon_texture("chevron-up" if open else "chevron-down")


class StepsControl:
	extends VBoxContainer
	var holder := Control.new()
	var color := Color.WHITE
	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL; add_theme_constant_override("separation", 14)
		holder.name = "Data"; holder.visible = false; add_child(holder)
		sort_children.connect(queue_redraw)
	func _draw() -> void:
		var circles: Array[Control] = []
		for row in get_children():
			if row != holder and row is Control and (row as Control).visible: circles.append(row.get_node("Badge") as Control)
		for i in circles.size() - 1:
			var a := circles[i].get_global_rect(); var b := circles[i + 1].get_global_rect()
			var x := a.get_center().x - global_position.x
			draw_line(Vector2(x, a.end.y - global_position.y + 4), Vector2(x, b.position.y - global_position.y - 4), color, 2.0)


class CarouselControl:
	extends VBoxContainer
	var scroll := ScrollContainer.new()
	var row := HBoxContainer.new()
	var nav := HBoxContainer.new()
	var previous := Button.new()
	var next := Button.new()
	var slides: Array[PanelContainer] = []
	var item_width := 300.0
	var slide_style: StyleBox
	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL; add_theme_constant_override("separation", 8)
		scroll.name = "Scroll"; scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL; add_child(scroll)
		row.name = "Slides"; row.add_theme_constant_override("separation", 12); scroll.add_child(row)
		nav.name = "Nav"; nav.alignment = BoxContainer.ALIGNMENT_END; add_child(nav)
		previous.icon = OpenUIDefaultComponents.icon_texture("chevron-left"); previous.tooltip_text = "Previous"; nav.add_child(previous)
		next.icon = OpenUIDefaultComponents.icon_texture("chevron-right"); next.tooltip_text = "Next"; nav.add_child(next)
		previous.pressed.connect(func() -> void: _step(-1)); next.pressed.connect(func() -> void: _step(1))
	func _step(direction: int) -> void:
		var target := clampi(scroll.scroll_horizontal + int(direction * (item_width + 12.0)), 0, maxi(0, int(row.size.x - scroll.size.x)))
		create_tween().tween_property(scroll, "scroll_horizontal", target, 0.18)
	func slide(index: int) -> Control:
		while slides.size() <= index:
			var card := PanelContainer.new(); card.name = "Slide%d" % slides.size(); card.custom_minimum_size.x = item_width
			var box := VBoxContainer.new(); box.name = "Content"; box.add_theme_constant_override("separation", 10); card.add_child(box)
			if slide_style != null: card.add_theme_stylebox_override("panel", slide_style)
			row.add_child(card); slides.append(card)
		return slides[index].get_node("Content") as Control


class ModalControl:
	extends Control
	signal bound_value(value: Variant)
	var layer := Control.new()
	var backdrop := ColorRect.new()
	var panel := PanelContainer.new()
	var title := Label.new()
	var close := Button.new()
	var body := VBoxContainer.new()
	var bound := false
	var locally_closed := false
	var streaming := false
	var width := 560.0
	func _init() -> void:
		set_meta("openui_self_wired", true); set_meta("openui_component_type", "Modal")
		layer.name = "Layer"; layer.set_as_top_level(true); layer.visible = false; layer.z_index = 100; add_child(layer)
		backdrop.name = "Backdrop"; backdrop.color = Color(0, 0, 0, 0.55); backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); layer.add_child(backdrop)
		backdrop.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: dismiss())
		panel.name = "Dialog"; layer.add_child(panel)
		var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 14); panel.add_child(box)
		var header := HBoxContainer.new(); header.name = "Header"; box.add_child(header)
		title.name = "Title"; title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; header.add_child(title)
		close.name = "Close"; close.flat = true; close.icon = OpenUIDefaultComponents.icon_texture("x"); close.tooltip_text = "Close"; header.add_child(close)
		close.pressed.connect(dismiss)
		var scroll := ScrollContainer.new(); scroll.name = "Scroll"; scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; box.add_child(scroll)
		body.name = "Content"; body.size_flags_horizontal = Control.SIZE_EXPAND_FILL; body.add_theme_constant_override("separation", 12); scroll.add_child(body)
		body.minimum_size_changed.connect(_fit)
	func _notification(what: int) -> void:
		if what == NOTIFICATION_ENTER_TREE: get_viewport().size_changed.connect(_fit)
		elif what == NOTIFICATION_EXIT_TREE and get_viewport().size_changed.is_connected(_fit): get_viewport().size_changed.disconnect(_fit)
	func _unhandled_key_input(event: InputEvent) -> void:
		if layer.visible and event.is_action_pressed("ui_cancel"): dismiss(); get_viewport().set_input_as_handled()
	func set_actions_disabled(disabled: bool) -> void: streaming = disabled
	func is_open() -> bool: return layer.visible
	func show_dialog(open: bool) -> void:
		layer.visible = open
		if open: _fit.call_deferred()
	func dismiss() -> void:
		if bound: bound_value.emit(false)
		else: locally_closed = true; show_dialog(false)
	func _fit() -> void:
		if not is_inside_tree(): return
		var view := get_viewport().get_visible_rect().size
		layer.position = Vector2.ZERO; layer.size = view
		var w := minf(width, view.x - 48.0)
		var h := minf(body.get_combined_minimum_size().y + 110.0, view.y * 0.85)
		panel.size = Vector2(w, h); panel.position = (view - panel.size) * 0.5


class TableControl:
	extends VBoxContainer
	const PAGE := 10
	var holder := Control.new()
	var frame := PanelContainer.new()
	var scroll := ScrollContainer.new()
	var grid := GridContainer.new()
	var pager := HBoxContainer.new()
	var info := Label.new()
	var previous := Button.new()
	var next := Button.new()
	var cells := {} # Vector2i(column, row) -> PanelContainer; row -1 is the header
	var columns_count := 0
	var rows_count := 0
	var page := 0
	var palette := OpenUITheme.new()
	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL; add_theme_constant_override("separation", 6)
		holder.name = "Columns"; holder.visible = false; add_child(holder)
		frame.name = "Frame"; add_child(frame)
		scroll.name = "Scroll"; scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; frame.add_child(scroll)
		grid.name = "Grid"; grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL; grid.add_theme_constant_override("h_separation", 0); grid.add_theme_constant_override("v_separation", 0); scroll.add_child(grid)
		pager.name = "Pager"; pager.alignment = BoxContainer.ALIGNMENT_END; add_child(pager)
		info.name = "Info"; pager.add_child(info)
		previous.icon = OpenUIDefaultComponents.icon_texture("chevron-left"); previous.tooltip_text = "Previous page"; pager.add_child(previous)
		next.icon = OpenUIDefaultComponents.icon_texture("chevron-right"); next.tooltip_text = "Next page"; pager.add_child(next)
		previous.pressed.connect(func() -> void: page = maxi(0, page - 1); _show_page())
		next.pressed.connect(func() -> void: page = mini(page + 1, _pages() - 1); _show_page())
	func cell(column: int, row: int) -> Control:
		var key := Vector2i(column, row)
		if not cells.has(key):
			var box := PanelContainer.new(); box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var content := VBoxContainer.new(); content.name = "Content"; box.add_child(content)
			var text := Label.new(); text.name = "Text"; text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; text.custom_minimum_size.x = 60; content.add_child(text)
			grid.add_child(box); cells[key] = box
		return (cells[key] as Control).get_node("Content") as Control
	func apply(props: Dictionary, colors: OpenUITheme) -> void:
		palette = colors
		var columns: Array[Dictionary] = []
		for column in OpenUIDefaultComponents.item_props(props.get("columns", [])):
			var data: Variant = column.get("data")
			columns.append({"label": OpenUIDefaultComponents.plain(column.get("label", "")), "data": data if data is Array else ([] if data == null else [data]), "type": str(column.get("type", "string"))})
		columns_count = columns.size(); rows_count = 0
		for column in columns: rows_count = maxi(rows_count, (column.data as Array).size())
		grid.columns = maxi(1, columns_count)
		frame.add_theme_stylebox_override("panel", palette._outlined_box(palette.surface, palette.faint.darkened(0.2), palette.radius, 0))
		var order := 0
		for row in range(-1, rows_count):
			for c in columns_count:
				var content := cell(c, row)
				var box := content.get_parent() as PanelContainer
				grid.move_child(box, order); order += 1
				var text := content.get_node("Text") as Label
				var numeric := str(columns[c].type) == "number"
				var style := StyleBoxFlat.new(); style.content_margin_left = 12; style.content_margin_right = 12; style.content_margin_top = 9; style.content_margin_bottom = 9
				style.border_width_bottom = 1; style.border_color = Color(palette.faint, 0.3)
				if row < 0:
					text.text = str(columns[c].label); style.bg_color = Color(palette.ink, 0.04)
					text.add_theme_color_override("font_color", palette.muted); text.add_theme_font_override("font", OpenUIDefaultComponents.bold_font(palette)); text.add_theme_font_size_override("font_size", 13)
				else:
					var value: Variant = columns[c].data[row] if row < (columns[c].data as Array).size() else null
					var is_component: bool = value is Dictionary and value.has("type") and value.has("props")
					text.visible = not is_component
					text.text = "" if is_component or value == null else OpenUIDefaultComponents.plain(value)
					text.add_theme_color_override("font_color", palette.ink); text.add_theme_font_size_override("font_size", 14)
					if numeric: text.add_theme_font_override("font", OpenUIDefaultComponents.tabular_font(palette))
					style.bg_color = Color.TRANSPARENT
				text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if numeric else HORIZONTAL_ALIGNMENT_LEFT
				box.add_theme_stylebox_override("panel", style)
		for key in cells:
			if key.x >= columns_count or key.y >= rows_count: (cells[key] as Control).visible = false
		page = clampi(page, 0, maxi(0, _pages() - 1))
		_show_page()
	func _pages() -> int: return maxi(1, ceili(float(rows_count) / PAGE))
	func _show_page() -> void:
		var start := page * PAGE; var end := mini(start + PAGE, rows_count)
		for key in cells:
			if key.x < columns_count and key.y < rows_count: (cells[key] as Control).visible = key.y < 0 or (key.y >= start and key.y < end)
		pager.visible = _pages() > 1
		info.text = "%d–%d of %d" % [start + 1, end, rows_count]
		info.add_theme_color_override("font_color", palette.muted)
		previous.disabled = page == 0; next.disabled = page >= _pages() - 1


class ColControl:
	extends VBoxContainer
	var header := Label.new()
	var values := Label.new()
	func _init() -> void:
		header.name = "Header"; add_child(header); values.name = "Values"; values.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(values)
	func table() -> TableControl:
		var parent := get_parent()
		return parent.get_parent() as TableControl if parent != null else null


class TagControl:
	extends PanelContainer
	var row := HBoxContainer.new()
	var picture := TextureRect.new()
	var text := Label.new()
	var holder := Control.new()
	func _init() -> void:
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_theme_constant_override("separation", 4); add_child(row)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; row.add_child(picture)
		text.name = "Text"; row.add_child(text)
		holder.name = "Data"; holder.visible = false; add_child(holder)


class ListBlockControl:
	extends VBoxContainer
	var variant := "number"
	var small := false
	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL; add_theme_constant_override("separation", 2)
		sort_children.connect(renumber)
	func renumber() -> void:
		var number := 1
		for child in get_children():
			if child is ListItemControl and (child as Control).visible:
				(child as ListItemControl).set_index(number, variant, small); number += 1


class ListItemControl:
	extends PanelContainer
	signal run_action(plan: Variant, label: String)
	var row := HBoxContainer.new()
	var badge := Label.new()
	var thumb := OpenUIMediaComponents.ImageControl.new()
	var texts := VBoxContainer.new()
	var title := Label.new()
	var subtitle := Label.new()
	var action_label := Label.new()
	var chevron := TextureRect.new()
	var plan: Variant = null
	var label_text := ""
	var clickable := false
	var palette := OpenUITheme.new()
	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL; mouse_filter = Control.MOUSE_FILTER_STOP
		row.add_theme_constant_override("separation", 12); add_child(row)
		badge.name = "Number"; badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; badge.custom_minimum_size = Vector2(26, 26); badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(badge)
		thumb.name = "Image"; thumb.custom_minimum_size = Vector2(44, 44); thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER; thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.add_child(thumb)
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; texts.add_theme_constant_override("separation", 0); row.add_child(texts)
		title.name = "Title"; title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; texts.add_child(title)
		subtitle.name = "Subtitle"; subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; texts.add_child(subtitle)
		action_label.name = "ActionLabel"; action_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(action_label)
		chevron.texture = OpenUIDefaultComponents.icon_texture("chevron-right"); chevron.custom_minimum_size = Vector2(16, 16); chevron.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; chevron.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; chevron.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(chevron)
		mouse_entered.connect(func() -> void: _style(true)); mouse_exited.connect(func() -> void: _style(false))
	func _gui_input(event: InputEvent) -> void:
		if clickable and event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT and get_global_rect().has_point(event.global_position):
			run_action.emit(plan, label_text); accept_event()
	func set_index(number: int, variant: String, small: bool) -> void:
		badge.text = str(number); badge.visible = variant != "image"
		thumb.visible = variant == "image" or has_meta("has_image")
		var circle := palette._box(Color(palette.chart1, 0.18), 13, 0); badge.add_theme_stylebox_override("normal", circle)
		badge.add_theme_color_override("font_color", palette.chart1); badge.add_theme_font_size_override("font_size", 12 if small else 13)
		title.add_theme_font_size_override("font_size", 14 if small else 15)
	func _style(hovered: bool) -> void:
		var box := palette._box(Color(palette.ink, 0.05) if hovered and clickable else Color.TRANSPARENT, palette.radius, 8)
		add_theme_stylebox_override("panel", box)


## One card of a card block; clicking it runs the block's shared action with the item's context.
class CardItemControl:
	extends PanelContainer
	signal run_action(plan: Variant, label: String)
	var kind := ""
	var box: BoxContainer
	var palette := OpenUITheme.new()
	var hovered := false
	var background := OpenUIMediaComponents.ImageControl.new()
	var shade := ColorRect.new()
	func _init(type_name: String) -> void:
		kind = type_name; size_flags_horizontal = Control.SIZE_EXPAND_FILL; mouse_filter = Control.MOUSE_FILTER_PASS
		background.name = "Background"; background.visible = false; background.mouse_filter = Control.MOUSE_FILTER_IGNORE; background.custom_minimum_size = Vector2.ZERO; add_child(background)
		shade.name = "Shade"; shade.visible = false; shade.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(shade)
		box = HBoxContainer.new() if kind == "SnippetCardItem" else VBoxContainer.new()
		box.name = "Content"; box.add_theme_constant_override("separation", 12 if kind == "SnippetCardItem" else 8); add_child(box)
		mouse_entered.connect(func() -> void: hovered = true; restyle()); mouse_exited.connect(func() -> void: hovered = false; restyle())
	func block() -> Control:
		var node := get_parent()
		while node != null:
			if str(node.get_meta("openui_type", "")).ends_with("CardBlock"): return node as Control
			node = node.get_parent()
		return null
	func block_action() -> Variant:
		var owner_block := block()
		return owner_block.get_meta("openui_props", {}).get("action") if owner_block != null else null
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT and get_global_rect().has_point(event.global_position):
			var plan: Variant = block_action()
			if plan == null: return
			var props: Dictionary = get_meta("openui_props", {})
			var context := {"itemIndex": get_index(), "itemId": props.get("id")}
			var heading := OpenUIDefaultComponents.card_title(props)
			if not heading.is_empty(): context["itemTitle"] = heading
			run_action.emit(OpenUIDefaultComponents.with_item_context(plan, context), heading); accept_event()
	func restyle() -> void:
		var clickable := block_action() != null
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if clickable else Control.CURSOR_ARROW
		var style := palette.card_box(false)
		var props: Dictionary = get_meta("openui_props", {})
		if kind == "ContextCardItem" and str(props.get("bgColor", "")) == "gray": style.bg_color = palette.surface.lerp(palette.faint, 0.18)
		if kind == "VisualCardItem" or background.visible: style.bg_color = palette.surface.darkened(0.2)
		style.content_margin_left = 14; style.content_margin_right = 14; style.content_margin_top = 12; style.content_margin_bottom = 12
		if hovered and clickable: style.border_color = palette.chart1
		add_theme_stylebox_override("panel", style)


class CardBlockControl:
	extends VBoxContainer
	var grid := OpenUILayoutComponents.GridControl.new()
	var scroll := ScrollContainer.new()
	var row := HBoxContainer.new()
	var carousel := false
	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.name = "Grid"; grid.max_columns = 2; grid.min_child_width = 240.0; add_child(grid)
		scroll.name = "Carousel"; scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; scroll.visible = false; add_child(scroll)
		row.name = "Row"; scroll.add_child(row)
		row.child_entered_tree.connect(func(child: Node) -> void: if child is Control: (child as Control).custom_minimum_size.x = 260.0)
	func host() -> Control: return row if carousel else grid


class ImageGalleryControl:
	extends VBoxContainer
	var grid := OpenUILayoutComponents.GridControl.new()
	var preview := Control.new()
	var preview_image := OpenUIMediaComponents.ImageControl.new()
	var preview_text := Label.new()
	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.name = "Grid"; grid.max_columns = 3; grid.min_child_width = 150.0; add_child(grid)
		preview.name = "Preview"; preview.set_as_top_level(true); preview.visible = false; preview.z_index = 100; add_child(preview)
		var shade := ColorRect.new(); shade.color = Color(0, 0, 0, 0.78); shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); preview.add_child(shade)
		shade.gui_input.connect(func(event: InputEvent) -> void: if event is InputEventMouseButton and event.pressed: preview.visible = false)
		var box := VBoxContainer.new(); box.name = "Box"; box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 48); box.mouse_filter = Control.MOUSE_FILTER_IGNORE; preview.add_child(box)
		preview_image.size_flags_vertical = Control.SIZE_EXPAND_FILL; preview_image.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.add_child(preview_image)
		preview_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; preview_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; box.add_child(preview_text)
	func open(image: Dictionary) -> void:
		preview.position = Vector2.ZERO; preview.size = get_viewport().get_visible_rect().size
		preview_image.load_source(str(image.get("src", ""))); preview_image.image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview_image.placeholder.text = OpenUIDefaultComponents.plain(image.get("alt", "Image"))
		var details := OpenUIDefaultComponents.plain(image.get("details", ""))
		preview_text.text = OpenUIDefaultComponents.plain(image.get("alt", "")) + ("\n" + details if not details.is_empty() else "")
		preview.visible = true


class CalloutControl:
	extends VBoxContainer
	signal bound_value(value: Variant)
	var panel := PanelContainer.new()
	var picture := TextureRect.new()
	var title := Label.new()
	var body := RichTextLabel.new()
	var timer := Timer.new()
	var bound := false
	var streaming := false
	func _init() -> void:
		set_meta("openui_self_wired", true); set_meta("openui_component_type", "Callout")
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.name = "Panel"; add_child(panel)
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); panel.add_child(row)
		picture.name = "Icon"; picture.custom_minimum_size = Vector2(20, 20); picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; picture.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; row.add_child(picture)
		var texts := VBoxContainer.new(); texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; texts.add_theme_constant_override("separation", 2); row.add_child(texts)
		title.name = "Title"; title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; texts.add_child(title)
		body.name = "Description"; body.bbcode_enabled = true; body.fit_content = true; body.scroll_active = false; body.selection_enabled = true; texts.add_child(body)
		timer.one_shot = true; timer.wait_time = 3.0; add_child(timer)
		timer.timeout.connect(func() -> void: if bound and not streaming: bound_value.emit(false))
	func set_actions_disabled(disabled: bool) -> void:
		streaming = disabled
		if not disabled and bound and panel.visible and timer.is_stopped() and is_inside_tree(): timer.start()


# ================================================================== registry hooks

static func supports(type_name: String) -> bool:
	return OWN_TYPES.has(type_name) or OpenUIDefaultInputs.supports(type_name) or OpenUIDefaultCharts.supports(type_name)


static func routes_slots(type_name: String) -> bool:
	return ROUTED.has(type_name)


static func create(type_name: String) -> Control:
	if OpenUIDefaultInputs.supports(type_name): return OpenUIDefaultInputs.create(type_name)
	if OpenUIDefaultCharts.supports(type_name): return OpenUIDefaultCharts.create(type_name)
	match type_name:
		"Stack": return OpenUIFlexContainer.new()
		"Card":
			var card := PanelContainer.new(); card.size_flags_horizontal = Control.SIZE_EXPAND_FILL; card.set_meta("openui_wrap_item", true)
			var flex := OpenUIFlexContainer.new(); flex.name = "Content"; card.add_child(flex)
			return card
		"Buttons":
			var buttons := OpenUIFlexContainer.new(); buttons.vertical = false; buttons.wrap = true; buttons.separation = 8; buttons.align = "center"
			return buttons
		"Tabs": return TabsControl.new()
		"TabItem": return TabItemControl.new()
		"Accordion": return AccordionControl.new()
		"AccordionItem": return AccordionItemControl.new()
		"Steps": return StepsControl.new()
		"Carousel": return CarouselControl.new()
		"Separator": return SeparatorControl.new()
		"Modal": return ModalControl.new()
		"CardHeader", "InlineHeader":
			var header := VBoxContainer.new(); header.size_flags_horizontal = Control.SIZE_EXPAND_FILL; header.add_theme_constant_override("separation", 2)
			for part in ["Title", "Subtitle"]:
				var label := Label.new(); label.name = part; label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; header.add_child(label)
			return header
		"TextContent":
			var rich := _rich(); rich.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			return rich
		"MarkDownRenderer":
			var panel := PanelContainer.new(); panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var rich := _rich(); rich.name = "Text"; panel.add_child(rich)
			return panel
		"Callout": return CalloutControl.new()
		"TextCallout":
			var callout := PanelContainer.new(); callout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var texts := VBoxContainer.new(); texts.name = "Texts"; texts.add_theme_constant_override("separation", 2); callout.add_child(texts)
			var title := Label.new(); title.name = "Title"; title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; texts.add_child(title)
			var body := _rich(); body.name = "Description"; texts.add_child(body)
			return callout
		"Image", "ImageBlock":
			var image := OpenUIMediaComponents.ImageControl.new(); image.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			return image
		"ImageGallery": return ImageGalleryControl.new()
		"CodeBlock": return _code_block()
		"Table": return TableControl.new()
		"Col": return ColControl.new()
		"Label":
			var label := Label.new(); label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			return label
		"Button": return Button.new()
		"IconButton":
			var icon_button := Button.new(); icon_button.expand_icon = false; icon_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var holder := Control.new(); holder.name = "Data"; holder.visible = false; icon_button.add_child(holder)
			return icon_button
		"TagBlock":
			var flow := HFlowContainer.new(); flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL; flow.add_theme_constant_override("h_separation", 6); flow.add_theme_constant_override("v_separation", 6)
			return flow
		"Tag": return TagControl.new()
		"Icon": return IconView.new()
		"EntityList":
			var entities := VBoxContainer.new(); entities.size_flags_horizontal = Control.SIZE_EXPAND_FILL; entities.add_theme_constant_override("separation", 0)
			return entities
		"ListBlock": return ListBlockControl.new()
		"ListItem": return ListItemControl.new()
		"Text", "BoldText":
			var text := VBoxContainer.new(); text.add_theme_constant_override("separation", 0); text.size_flags_horizontal = Control.SIZE_SHRINK_END
			for part in ["Value", "Subtext"]:
				var label := Label.new(); label.name = part; text.add_child(label)
			return text
		"IconText", "ImageText":
			var row := BoxContainer.new(); row.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_theme_constant_override("separation", 10)
			var holder := Control.new(); holder.name = "Data"; holder.visible = false; row.add_child(holder)
			if type_name == "IconText":
				var badge := PanelContainer.new(); badge.name = "Badge"; badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER; badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; row.add_child(badge)
				var glyph := TextureRect.new(); glyph.name = "Glyph"; glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; badge.add_child(glyph)
			else:
				var thumb := OpenUIMediaComponents.ImageControl.new(); thumb.name = "Thumb"; thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER; thumb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; row.add_child(thumb)
			var texts := VBoxContainer.new(); texts.name = "Texts"; texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER; texts.add_theme_constant_override("separation", 0); row.add_child(texts)
			for part in ["Title", "Subtitle"]:
				var label := Label.new(); label.name = part; label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; texts.add_child(label)
			return row
		"ImageTextLarge":
			var large := VBoxContainer.new(); large.size_flags_horizontal = Control.SIZE_EXPAND_FILL; large.add_theme_constant_override("separation", 4)
			var banner := OpenUIMediaComponents.ImageControl.new(); banner.name = "Banner"; banner.custom_minimum_size = Vector2(0, 150); large.add_child(banner)
			for part in ["Title", "Subtitle"]:
				var label := Label.new(); label.name = part; label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; large.add_child(label)
			return large
		"MetricIndicatorInline", "MetricIndicatorWithStrikethrough":
			var metric := VBoxContainer.new(); metric.size_flags_horizontal = Control.SIZE_EXPAND_FILL; metric.add_theme_constant_override("separation", 2)
			var line := HFlowContainer.new(); line.name = "Line"; line.add_theme_constant_override("h_separation", 8); metric.add_child(line)
			var value := Label.new(); value.name = "Value"; line.add_child(value)
			var previous := OpenUITextComponents.StyledTextControl.new(); previous.name = "Previous"; previous.line_through = true; previous.size_flags_vertical = Control.SIZE_SHRINK_CENTER; line.add_child(previous)
			var trend := Label.new(); trend.name = "Trend"; trend.size_flags_vertical = Control.SIZE_SHRINK_CENTER; line.add_child(trend)
			var inline_sub := Label.new(); inline_sub.name = "InlineSubtext"; inline_sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER; line.add_child(inline_sub)
			var subtext := Label.new(); subtext.name = "Subtext"; subtext.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; metric.add_child(subtext)
			return metric
		"SnippetCardItem", "OverviewCardItem", "ContextCardItem", "CompositeCardItem", "VisualCardItem":
			var item := CardItemControl.new(type_name)
			if type_name == "ContextCardItem":
				for part in ["Title", "Slot", "Body"]:
					var node: Control = VBoxContainer.new() if part == "Slot" else (_rich() if part == "Body" else Label.new())
					node.name = part; item.box.add_child(node)
				(item.box.get_node("Title") as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			elif type_name == "CompositeCardItem":
				for part in ["Header", "Body"]:
					var part_box := VBoxContainer.new(); part_box.name = part; part_box.add_theme_constant_override("separation", 8); item.box.add_child(part_box)
				var footer := HBoxContainer.new(); footer.name = "Footer"; item.box.add_child(footer)
				var price := VBoxContainer.new(); price.name = "Price"; price.size_flags_horizontal = Control.SIZE_EXPAND_FILL; price.size_flags_vertical = Control.SIZE_SHRINK_CENTER; footer.add_child(price)
				var action := VBoxContainer.new(); action.name = "Action"; action.size_flags_vertical = Control.SIZE_SHRINK_CENTER; footer.add_child(action)
			elif type_name == "VisualCardItem":
				item.custom_minimum_size.y = 220
				var top := VBoxContainer.new(); top.name = "Top"; top.size_flags_vertical = Control.SIZE_EXPAND_FILL; item.box.add_child(top)
				var bottom := PanelContainer.new(); bottom.name = "Bottom"; item.box.add_child(bottom)
				var body := VBoxContainer.new(); body.name = "Body"; bottom.add_child(body)
			return item
		"SnippetCardBlock", "OverviewCardBlock", "ContextCardBlock", "CompositeCardBlock", "VisualCardBlock": return CardBlockControl.new()
	return DataItemControl.new()


static func content(control: Control, type_name: String) -> Control:
	if OpenUIDefaultInputs.supports(type_name): return OpenUIDefaultInputs.content(control, type_name)
	if OpenUIDefaultCharts.supports(type_name): return OpenUIDefaultCharts.content(control, type_name)
	match type_name:
		"Card": return control.get_node("Content") as Control
		"Tabs": return (control as TabsControl).pages
		"TabItem": return (control as TabItemControl).body
		"Accordion": return (control as AccordionControl).list
		"AccordionItem": return (control as AccordionItemControl).body
		"Steps": return (control as StepsControl).holder
		"Modal": return (control as ModalControl).body
		"Table": return (control as TableControl).holder
		"Tag": return (control as TagControl).holder
		"IconButton", "IconText", "ImageText": return control.get_node("Data") as Control
		"ContextCardItem": return (control as CardItemControl).box.get_node("Slot") as Control
		"SnippetCardItem", "OverviewCardItem", "CompositeCardItem", "VisualCardItem": return (control as CardItemControl).box
		"SnippetCardBlock", "OverviewCardBlock", "ContextCardBlock", "CompositeCardBlock", "VisualCardBlock": return (control as CardBlockControl).host()
	return control


static func slot_host(control: Control, type_name: String, slot: String) -> Control:
	var parts := slot.split("/")
	match type_name:
		"Form": return OpenUIDefaultInputs.slot_host(control, type_name, slot)
		"Col":
			var table := (control as ColControl).table()
			if table == null: return null
			var row := int(parts[1]) if parts.size() > 1 and parts[1].is_valid_int() else 0
			return table.cell(control.get_index(), row)
		"Carousel":
			return (control as CarouselControl).slide(int(parts[1]) if parts.size() > 1 and parts[1].is_valid_int() else 0)
		"CompositeCardItem":
			var box := (control as CardItemControl).box
			match parts[0]:
				"header": return box.get_node("Header") as Control
				"body": return box.get_node("Body") as Control
				"footer": return box.get_node("Footer/Action" if parts.size() > 1 and parts[1] == "button" else "Footer/Price") as Control
		"VisualCardItem":
			var box := (control as CardItemControl).box
			return box.get_node("Top") as Control if parts[0] == "tag" else box.get_node("Bottom/Body") as Control
	return null


static func update(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	if OpenUIDefaultInputs.supports(type_name): OpenUIDefaultInputs.update(control, type_name, props, palette); return
	if OpenUIDefaultCharts.supports(type_name): OpenUIDefaultCharts.update(control, type_name, props, palette); return
	match type_name:
		"Stack": _flex(control as OpenUIFlexContainer, props, "column")
		"Card":
			var variant := str(props.get("variant", "card"))
			control.add_theme_stylebox_override("panel", surface_box(palette, variant))
			_flex(control.get_node("Content") as OpenUIFlexContainer, props, "column")
		"Buttons":
			var buttons := control as OpenUIFlexContainer
			buttons.vertical = str(props.get("direction", "row")) == "column"; buttons.wrap = not buttons.vertical; buttons.align = "stretch" if buttons.vertical else "center"; buttons.queue_sort()
		"Tabs": (control as TabsControl).apply(props, palette)
		"TabItem":
			var tab := control as TabItemControl
			tab.value = plain(props.get("value", ""))
			var tabs := tab.tabs()
			tab.set_open(tabs == null or tabs.active == tab.value)
		"Accordion":
			var accordion := control as AccordionControl
			accordion.add_theme_stylebox_override("panel", palette._outlined_box(palette.surface, palette.faint.darkened(0.2), palette.radius, 0))
			accordion.apply(props)
		"AccordionItem":
			var item := control as AccordionItemControl
			item.value = plain(props.get("value", ""))
			item.header.text = plain(props.get("trigger", item.value))
			item.rule.color = Color(palette.faint, 0.35)
			var flat := StyleBoxFlat.new(); flat.bg_color = Color.TRANSPARENT; flat.content_margin_left = 14; flat.content_margin_right = 14
			var hover := flat.duplicate() as StyleBoxFlat; hover.bg_color = Color(palette.ink, 0.04)
			for state in ["normal", "pressed", "focus"]: item.header.add_theme_stylebox_override(state, flat)
			item.header.add_theme_stylebox_override("hover", hover)
			item.header.add_theme_font_override("font", bold_font(palette))
			for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: item.header.add_theme_color_override(color_name, palette.ink)
			var accordion := item.accordion_control()
			item.set_open(accordion != null and accordion.open_value == item.value)
			if accordion != null: accordion.refresh.call_deferred()
		"Steps": _update_steps(control as StepsControl, props, palette)
		"Carousel":
			var carousel := control as CarouselControl
			var slides: Array = props.get("children", []) if props.get("children") is Array else []
			carousel.slide_style = surface_box(palette, str(props.get("variant", "card")))
			for i in carousel.slides.size():
				carousel.slides[i].visible = i < slides.size()
				carousel.slides[i].add_theme_stylebox_override("panel", carousel.slide_style)
			carousel.nav.visible = slides.size() > 1
		"Separator":
			var line := control as SeparatorControl
			line.vertical = str(props.get("orientation", "horizontal")) == "vertical"
			line.color = Color(palette.faint, 0.45)
			line.custom_minimum_size = Vector2(9, 24) if line.vertical else Vector2(0, 9)
			line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if line.vertical else Control.SIZE_EXPAND_FILL
			line.size_flags_vertical = Control.SIZE_EXPAND_FILL if line.vertical else Control.SIZE_SHRINK_CENTER
			line.queue_redraw()
		"Modal": _update_modal(control as ModalControl, props, palette)
		"CardHeader", "InlineHeader":
			var heading := control.get_node("Title") as Label
			heading.text = plain(props.get("title", props.get("heading", ""))); heading.visible = not heading.text.is_empty()
			heading.add_theme_font_override("font", bold_font(palette)); heading.add_theme_font_size_override("font_size", 18 if type_name == "CardHeader" else 16)
			heading.add_theme_color_override("font_color", palette.ink)
			var sub := control.get_node("Subtitle") as Label
			sub.text = plain(props.get("subtitle", props.get("description", ""))); sub.visible = not sub.text.is_empty()
			sub.add_theme_color_override("font_color", palette.muted); sub.add_theme_font_size_override("font_size", 14 if type_name == "CardHeader" else 13)
		"TextContent":
			var size_name := str(props.get("size", "default"))
			var font_size: int = {"small": 13, "small-heavy": 13, "large": 19, "large-heavy": 24}.get(size_name, 15)
			_set_markdown(control as RichTextLabel, plain(props.get("text", "")), palette, font_size, size_name.ends_with("heavy"))
		"MarkDownRenderer":
			control.add_theme_stylebox_override("panel", surface_box(palette, str(props.get("variant", "clear"))))
			_set_markdown(control.get_node("Text") as RichTextLabel, plain(props.get("textMarkdown", "")), palette, 15, false)
		"Callout": _update_callout(control as CalloutControl, props, palette)
		"TextCallout":
			var accent := variant_color(palette, str(props.get("variant", "neutral")))
			control.add_theme_stylebox_override("panel", _accent_box(palette, accent))
			var title := control.get_node("Texts/Title") as Label
			title.text = plain(props.get("title", "")); title.visible = not title.text.is_empty(); title.add_theme_font_override("font", bold_font(palette)); title.add_theme_color_override("font_color", accent.lerp(palette.ink, 0.35))
			var body := control.get_node("Texts/Description") as RichTextLabel
			_set_markdown(body, plain(props.get("description", "")), palette, 14, false); body.visible = not plain(props.get("description", "")).is_empty()
		"Image", "ImageBlock":
			var image := control as OpenUIMediaComponents.ImageControl
			var alt := plain(props.get("alt", ""))
			image.placeholder.text = (alt if not alt.is_empty() else "Image") if type_name == "Image" else ("Loading image…" if not plain(props.get("src", "")).is_empty() else alt)
			image.placeholder.add_theme_color_override("font_color", palette.muted)
			image.custom_minimum_size = Vector2(0, 220 if type_name == "ImageBlock" else 200)
			image.image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			image.tooltip_text = alt
			image.add_theme_stylebox_override("panel", palette._box(palette.surface.lightened(0.05), palette.radius, 0))
			image.load_source(plain(props.get("src", "")))
		"ImageGallery": _update_gallery(control as ImageGalleryControl, props, palette)
		"CodeBlock":
			var code := plain(props.get("codeString", ""))
			(control.get_node("Box/Header/Language") as Label).text = plain(props.get("language", "code")).to_upper()
			(control.get_node("Box/Header/Language") as Label).add_theme_color_override("font_color", palette.muted)
			var edit := control.get_node("Box/Code") as TextEdit
			if edit.text != code: edit.text = code
			edit.add_theme_color_override("font_readonly_color", palette.ink); edit.add_theme_color_override("font_color", palette.ink)
			edit.syntax_highlighter = _highlighter(palette)
			control.add_theme_stylebox_override("panel", palette._outlined_box(palette.background.lerp(palette.surface, 0.45), palette.faint.darkened(0.3), palette.radius, 10))
		"Table": (control as TableControl).apply(props, palette)
		"Col":
			var column := control as ColControl
			column.header.text = plain(props.get("label", "")); column.header.add_theme_font_override("font", bold_font(palette))
			var data: Variant = props.get("data")
			var lines: Array[String] = []
			for value in (data if data is Array else [data]):
				if not (value is Dictionary and value.has("type")): lines.append(plain(value))
			column.values.text = "\n".join(lines); column.values.visible = column.table() == null
			column.header.visible = column.table() == null
		"Label":
			(control as Label).text = plain(props.get("text", "")); control.add_theme_font_override("font", bold_font(palette)); control.add_theme_font_size_override("font_size", 14)
		"Button": _update_button(control as Button, props, palette)
		"IconButton":
			var button := control as Button
			button.text = ""; button.tooltip_text = plain(props.get("name", ""))
			button.icon = nested_icon(props.get("icon"))
			var amount: int = {"extra-small": 26, "small": 32, "medium": 38, "large": 46}.get(str(props.get("size", "medium")), 38)
			button.custom_minimum_size = Vector2(amount, amount); button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_button_style(button, str(props.get("variant", "secondary")), "normal", palette, 999.0 if str(props.get("shape", "square")) == "circle" else palette.radius)
		"TagBlock":
			var flow := control as HFlowContainer
			var tags: Array = props.get("tags", []) if props.get("tags") is Array else []
			while flow.get_child_count() < tags.size(): flow.add_child(TagControl.new())
			for i in flow.get_child_count():
				var tag := flow.get_child(i) as TagControl
				tag.visible = i < tags.size()
				if i < tags.size(): _style_tag(tag, plain(tags[i]), null, str(props.get("size", "md")), "neutral", palette)
		"Tag": _style_tag(control as TagControl, plain(props.get("text", "")), props.get("icon"), str(props.get("size", "md")), str(props.get("variant", "neutral")), palette)
		"Icon":
			var icon := control as IconView
			icon.picture.texture = icon_texture(plain(props.get("name", "")), plain(props.get("category", "")))
			icon.picture.self_modulate = palette.ink
			icon.tooltip_text = plain(props.get("name", ""))
		"EntityList": _update_entities(control as VBoxContainer, props, palette)
		"ListBlock":
			var block := control as ListBlockControl
			block.variant = str(props.get("variant", "number")); block.small = str(props.get("size", "default")) == "small"
			block.queue_sort()
		"ListItem": _update_list_item(control as ListItemControl, props, palette)
		"Text", "BoldText": _update_text_line(control, type_name, props, palette)
		"IconText", "ImageText": _update_icon_text(control as BoxContainer, type_name, props, palette)
		"ImageTextLarge":
			var banner := control.get_node("Banner") as OpenUIMediaComponents.ImageControl
			banner.placeholder.text = plain(props.get("alt", "Image")); banner.image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			banner.add_theme_stylebox_override("panel", palette._box(palette.surface.lightened(0.05), palette.radius, 0)); banner.load_source(plain(props.get("src", "")))
			_texts(control.get_node("Title") as Label, control.get_node("Subtitle") as Label, props, palette, true)
		"MetricIndicatorInline", "MetricIndicatorWithStrikethrough": _update_metric(control, type_name, props, palette)
		"SnippetCardItem", "OverviewCardItem", "ContextCardItem", "CompositeCardItem", "VisualCardItem": _update_card_item(control as CardItemControl, type_name, props, palette)
		"SnippetCardBlock", "OverviewCardBlock", "ContextCardBlock", "CompositeCardBlock", "VisualCardBlock":
			var block := control as CardBlockControl
			block.carousel = str(props.get("layout", "grid")) == "carousel" and type_name != "SnippetCardBlock"
			block.grid.visible = not block.carousel; block.scroll.visible = block.carousel
			var gap := gap_px(props.get("gap"), 12)
			block.grid.add_theme_constant_override("h_separation", gap); block.grid.add_theme_constant_override("v_separation", gap); block.row.add_theme_constant_override("separation", gap)
			block.grid.min_child_width = 240.0 if props.get("responsive") != false else 0.0
			block.grid.fit_columns()
			for item in block.host().get_children():
				if item is CardItemControl: (item as CardItemControl).restyle.call_deferred()
		_: update_data_item(control, type_name, props, palette)


# ================================================================== component helpers

static func _flex(flex: OpenUIFlexContainer, props: Dictionary, default_direction: String) -> void:
	flex.vertical = str(props.get("direction", default_direction)) != "row"
	flex.separation = gap_px(props.get("gap"), 12)
	var align := str(props.get("align", "stretch"))
	flex.align = "center" if align == "baseline" else align
	flex.justify = str(props.get("justify", "start"))
	flex.wrap = bool(props.get("wrap", false)) if props.get("wrap") is bool else false
	flex.wrap_min_width = 240.0 if flex.wrap and not flex.vertical else 0.0
	flex.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flex.queue_sort(); flex.update_minimum_size()


static func _update_steps(steps: StepsControl, props: Dictionary, palette: OpenUITheme) -> void:
	var items := item_props(props.get("items", []))
	steps.color = Color(palette.faint, 0.6)
	var rows: Array[Node] = []
	for child in steps.get_children(): if child != steps.holder: rows.append(child)
	while rows.size() < items.size():
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); steps.add_child(row); rows.append(row)
		var badge := Label.new(); badge.name = "Badge"; badge.custom_minimum_size = Vector2(28, 28); badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; row.add_child(badge)
		var texts := VBoxContainer.new(); texts.name = "Texts"; texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; texts.add_theme_constant_override("separation", 2); row.add_child(texts)
		var title := Label.new(); title.name = "Title"; title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; texts.add_child(title)
		var details := _rich(); details.name = "Details"; texts.add_child(details)
	for i in rows.size():
		var row := rows[i] as Control
		row.visible = i < items.size()
		if i >= items.size(): continue
		var badge := row.get_node("Badge") as Label
		badge.text = str(i + 1); badge.add_theme_stylebox_override("normal", palette._outlined_box(Color(palette.chart1, 0.16), palette.chart1, 14, 0))
		badge.add_theme_color_override("font_color", palette.chart1); badge.add_theme_font_override("font", bold_font(palette)); badge.add_theme_font_size_override("font_size", 13)
		var title := row.get_node("Texts/Title") as Label
		title.text = plain(items[i].get("title", "")); title.add_theme_font_override("font", bold_font(palette))
		var details := row.get_node("Texts/Details") as RichTextLabel
		_set_markdown(details, plain(items[i].get("details", "")), palette, 14, false, palette.muted)
	steps.queue_redraw()


static func _update_modal(modal: ModalControl, props: Dictionary, palette: OpenUITheme) -> void:
	var raw: Dictionary = modal.get_meta("openui_props", {})
	modal.bound = raw.get("open") is Dictionary and (raw.open as Dictionary).has("$binding")
	var open: Variant = props.get("open")
	var wanted: bool = (open == true or str(open) == "true") if modal.bound or open != null else true
	if wanted and modal.locally_closed and not modal.bound: wanted = false
	modal.title.text = plain(props.get("title", "")); modal.title.add_theme_font_override("font", bold_font(palette)); modal.title.add_theme_font_size_override("font_size", 18)
	modal.width = {"sm": 420.0, "lg": 780.0}.get(str(props.get("size", "md")), 560.0)
	modal.panel.add_theme_stylebox_override("panel", palette._outlined_box(palette.surface, palette.faint.darkened(0.1), palette.radius + 2.0, 20))
	modal.show_dialog(wanted)


static func _update_callout(callout: CalloutControl, props: Dictionary, palette: OpenUITheme) -> void:
	var variant := str(props.get("variant", "info"))
	# upstream maps "error" onto its warning style
	var shown_variant := "warning" if variant == "error" else variant
	var accent := variant_color(palette, shown_variant)
	var raw: Dictionary = callout.get_meta("openui_props", {})
	callout.bound = raw.get("visible") is Dictionary and (raw.visible as Dictionary).has("$binding")
	var value: Variant = props.get("visible")
	var shown: bool = true if not callout.bound else (value == true or str(value) == "true")
	callout.panel.visible = shown
	if not shown: callout.timer.stop()
	elif callout.bound and not callout.streaming and callout.timer.is_stopped() and callout.is_inside_tree(): callout.timer.start()
	callout.panel.add_theme_stylebox_override("panel", _accent_box(palette, accent))
	callout.picture.texture = icon_texture({"success": "circle-check", "warning": "triangle-alert", "neutral": "info"}.get(shown_variant, "info"))
	callout.picture.self_modulate = accent
	callout.title.text = plain(props.get("title", "")); callout.title.visible = not callout.title.text.is_empty()
	callout.title.add_theme_font_override("font", bold_font(palette)); callout.title.add_theme_color_override("font_color", palette.ink)
	_set_markdown(callout.body, plain(props.get("description", "")), palette, 14, false, palette.ink.lerp(palette.muted, 0.4))


static func _update_gallery(gallery: ImageGalleryControl, props: Dictionary, palette: OpenUITheme) -> void:
	var images: Array = props.get("images", []) if props.get("images") is Array else []
	while gallery.grid.get_child_count() < images.size():
		var tile := OpenUIMediaComponents.ImageControl.new(); tile.custom_minimum_size = Vector2(0, 130); tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var index := gallery.grid.get_child_count()
		tile.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and index < (gallery.get_meta("images", []) as Array).size(): gallery.open(gallery.get_meta("images")[index]))
		gallery.grid.add_child(tile)
	gallery.set_meta("images", images)
	for i in gallery.grid.get_child_count():
		var tile := gallery.grid.get_child(i) as OpenUIMediaComponents.ImageControl
		tile.visible = i < images.size()
		if i >= images.size(): continue
		var image: Dictionary = images[i] if images[i] is Dictionary else {}
		tile.placeholder.text = plain(image.get("alt", "Image")); tile.placeholder.add_theme_color_override("font_color", palette.muted)
		tile.image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; tile.tooltip_text = plain(image.get("details", image.get("alt", "")))
		tile.add_theme_stylebox_override("panel", palette._box(palette.surface.lightened(0.05), palette.radius, 0))
		tile.load_source(plain(image.get("src", "")))
	gallery.grid.fit_columns()


static func _update_button(button: Button, props: Dictionary, palette: OpenUITheme) -> void:
	button.text = plain(props.get("label", "Button"))
	var size_name := str(props.get("size", "medium"))
	button.add_theme_font_size_override("font_size", {"extra-small": 12, "small": 14, "large": 17}.get(size_name, 15))
	button.custom_minimum_size = Vector2(0, {"extra-small": 26, "small": 32, "large": 46}.get(size_name, 38))
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_button_style(button, str(props.get("variant", "primary")), str(props.get("type", "normal")), palette, palette.radius)


static func _button_style(button: Button, variant: String, kind: String, palette: OpenUITheme, radius: float) -> void:
	var accent := palette.danger if kind == "destructive" else palette.chart1
	var on_accent := Color("16191d") if accent.get_luminance() > 0.45 else Color.WHITE
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box := StyleBoxFlat.new(); box.set_corner_radius_all(int(radius))
		box.content_margin_left = 16; box.content_margin_right = 16; box.content_margin_top = 6; box.content_margin_bottom = 6
		match variant:
			"secondary":
				box.bg_color = Color(palette.ink, 0.1 if state == "hover" else (0.14 if state == "pressed" else 0.04)); box.set_border_width_all(1); box.border_color = Color(palette.faint, 0.9) if state != "hover" else palette.muted
			"tertiary":
				box.bg_color = Color(palette.ink, 0.08 if state == "hover" else (0.12 if state == "pressed" else 0.0))
			_:
				box.bg_color = accent.lightened(0.1) if state == "hover" else (accent.darkened(0.15) if state == "pressed" else accent)
		if state == "disabled": box.bg_color = Color(palette.faint, 0.25); box.border_color = Color(palette.faint, 0.4)
		if state == "focus": box.bg_color = Color.TRANSPARENT; box.set_border_width_all(2); box.border_color = Color(accent, 0.55)
		button.add_theme_stylebox_override(state, box)
	var ink := on_accent if variant == "primary" else (accent if kind == "destructive" else palette.ink)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		button.add_theme_color_override(color_name, ink)
	button.add_theme_color_override("font_disabled_color", palette.muted)
	button.add_theme_font_override("font", bold_font(palette))


static func _style_tag(tag: TagControl, text: String, icon: Variant, size_name: String, variant: String, palette: OpenUITheme) -> void:
	var color := variant_color(palette, variant)
	var font_size: int = {"sm": 12, "lg": 15}.get(size_name, 13)
	tag.text.text = text; tag.text.add_theme_font_size_override("font_size", font_size)
	var box := palette.badge_box(color); box.set_corner_radius_all(999)
	box.content_margin_left = 9; box.content_margin_right = 9; box.content_margin_top = 2 if size_name == "sm" else 4; box.content_margin_bottom = box.content_margin_top
	if variant == "neutral": box.bg_color = Color(palette.ink, 0.08)
	tag.add_theme_stylebox_override("panel", box)
	var ink := palette.ink.lerp(palette.muted, 0.2) if variant == "neutral" else palette.badge_ink(color)
	tag.text.add_theme_color_override("font_color", ink)
	tag.picture.texture = nested_icon(icon); tag.picture.visible = tag.picture.texture != null
	tag.picture.custom_minimum_size = Vector2(font_size + 1, font_size + 1); tag.picture.self_modulate = ink


static func _update_entities(list: VBoxContainer, props: Dictionary, palette: OpenUITheme) -> void:
	var small := str(props.get("size", "default")) == "small"
	var entries: Array = []
	if not small and props.get("header") is Dictionary: entries.append([props.header, "header"])
	for row in props.get("rows", []) if props.get("rows") is Array else []:
		if row is Dictionary: entries.append([row, "row"])
	if not small and props.get("footer") is Dictionary: entries.append([props.footer, "footer"])
	while list.get_child_count() < entries.size():
		var line := PanelContainer.new(); list.add_child(line)
		var row := HBoxContainer.new(); row.name = "Row"; line.add_child(row)
		var left := Label.new(); left.name = "Left"; left.size_flags_horizontal = Control.SIZE_EXPAND_FILL; left.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; row.add_child(left)
		var right := Label.new(); right.name = "Right"; right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; row.add_child(right)
	for i in list.get_child_count():
		var line := list.get_child(i) as PanelContainer
		line.visible = i < entries.size()
		if i >= entries.size(): continue
		var entry: Dictionary = entries[i][0]; var role: String = entries[i][1]
		var left := line.get_node("Row/Left") as Label; var right := line.get_node("Row/Right") as Label
		left.text = plain(entry.get("left", "")); right.text = plain(entry.get("right", ""))
		var font_size := 13 if small else 14
		for label in [left, right]:
			label.add_theme_font_size_override("font_size", font_size)
			label.remove_theme_font_override("font")
			if role != "row": label.add_theme_font_override("font", bold_font(palette))
		left.add_theme_color_override("font_color", palette.muted if role == "row" else palette.ink)
		right.add_theme_color_override("font_color", palette.ink)
		if str(entry.get("rightVariant", "text")) == "number" and role == "row": right.add_theme_font_override("font", tabular_font(palette))
		var style := StyleBoxFlat.new(); style.bg_color = Color.TRANSPARENT; style.content_margin_top = 4 if small else 7; style.content_margin_bottom = style.content_margin_top
		style.border_color = Color(palette.faint, 0.3)
		if role == "header": style.border_width_bottom = 1
		elif role == "footer": style.border_width_top = 1
		elif i < entries.size() - 1 and str(entries[i + 1][1]) == "row" and not small: style.border_width_bottom = 1; style.border_color = Color(palette.faint, 0.15)
		line.add_theme_stylebox_override("panel", style)


static func _update_list_item(item: ListItemControl, props: Dictionary, palette: OpenUITheme) -> void:
	item.palette = palette
	item.title.text = plain(props.get("title", "")); item.title.add_theme_font_override("font", bold_font(palette))
	item.subtitle.text = plain(props.get("subtitle", "")); item.subtitle.visible = not item.subtitle.text.is_empty()
	item.subtitle.add_theme_color_override("font_color", palette.muted); item.subtitle.add_theme_font_size_override("font_size", 13)
	var image: Variant = props.get("image")
	if image is Dictionary and not plain(image.get("src", "")).is_empty():
		item.set_meta("has_image", true); item.thumb.placeholder.text = plain(image.get("alt", "")).left(1)
		item.thumb.image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; item.thumb.load_source(plain(image.src))
	else:
		item.remove_meta("has_image")
	item.thumb.add_theme_stylebox_override("panel", palette._box(palette.surface.lightened(0.06), palette.radius, 0))
	item.plan = props.get("action")
	item.clickable = item.plan != null
	item.label_text = plain(props.get("actionLabel", "")) if not plain(props.get("actionLabel", "")).is_empty() else item.title.text
	item.action_label.text = plain(props.get("actionLabel", "")); item.action_label.visible = item.clickable and not item.action_label.text.is_empty()
	item.action_label.add_theme_color_override("font_color", palette.chart1); item.action_label.add_theme_font_size_override("font_size", 13)
	item.chevron.visible = item.clickable; item.chevron.self_modulate = palette.muted
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if item.clickable else Control.CURSOR_ARROW
	var parent := item.get_parent() as ListBlockControl
	item.set_index(item.get_index() + 1, parent.variant if parent != null else "number", parent.small if parent != null else false)
	if parent != null: parent.queue_sort()
	item._style(false)


static func _update_text_line(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	var value := control.get_node("Value") as Label
	var sub := control.get_node("Subtext") as Label
	var font_size: int = {"xs": 12, "sm": 14, "lg": 19}.get(str(props.get("size", "md")), 16)
	value.text = plain(props.get("value", "")); value.add_theme_font_size_override("font_size", font_size + (1 if type_name == "BoldText" else 0))
	value.remove_theme_font_override("font")
	if type_name == "BoldText": value.add_theme_font_override("font", bold_font(palette))
	if str(props.get("variant", "text")) == "number": value.add_theme_font_override("font", bold_tabular_font(palette) if type_name == "BoldText" else tabular_font(palette))
	value.add_theme_color_override("font_color", palette.ink)
	sub.text = plain(props.get("subtext", "")); sub.visible = not sub.text.is_empty()
	sub.add_theme_font_size_override("font_size", maxi(11, font_size - 3))
	var sub_variant := str(props.get("subtextVariant", "text"))
	var sub_color := palette.muted
	if sub_variant == "metric": sub_color = palette.success if sub.text.begins_with("+") else (palette.danger if sub.text.begins_with("-") or sub.text.begins_with("−") else palette.muted)
	sub.add_theme_color_override("font_color", sub_color)
	if sub_variant == "number" or sub_variant == "metric": sub.add_theme_font_override("font", tabular_font(palette))
	# right-hand values of snippet cards sit at the end of the row
	var in_snippet := control.get_parent() != null and control.get_parent().get_parent() is CardItemControl and (control.get_parent().get_parent() as CardItemControl).kind == "SnippetCardItem"
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if in_snippet else HORIZONTAL_ALIGNMENT_LEFT
	sub.horizontal_alignment = value.horizontal_alignment
	control.size_flags_horizontal = Control.SIZE_SHRINK_END if in_snippet else Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER if in_snippet else Control.SIZE_FILL


static func _update_icon_text(row: BoxContainer, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	row.vertical = str(props.get("layout", "horizontal")) == "vertical"
	if type_name == "IconText":
		var size_px: int = {"xs": 12, "s": 16, "sm": 16, "m": 20, "md": 20, "l": 26, "lg": 26, "xl": 32}.get(str(props.get("iconSize", "m")), 20)
		var variant := str(props.get("iconVariant", "neutral"))
		var badge := row.get_node("Badge") as PanelContainer
		var glyph := badge.get_node("Glyph") as TextureRect
		glyph.texture = nested_icon(props.get("icon")); glyph.custom_minimum_size = Vector2(size_px, size_px)
		var fill := Color(palette.ink, 0.08); var ink := palette.ink
		match variant:
			"info", "success", "warning", "danger":
				var tone := variant_color(palette, variant); fill = Color(tone, 0.18); ink = tone.lerp(palette.ink, 0.15)
			"inverted": fill = palette.ink; ink = palette.background
			"filled": fill = palette.chart1; ink = Color("16191d") if palette.chart1.get_luminance() > 0.45 else Color.WHITE
			"soft": fill = Color(palette.chart1, 0.18); ink = palette.chart1
		glyph.self_modulate = ink
		badge.add_theme_stylebox_override("panel", palette._box(fill, palette.radius, int(size_px * 0.4)))
	else:
		var thumb := row.get_node("Thumb") as OpenUIMediaComponents.ImageControl
		var amount := number(props.get("imageSize"), 44.0)
		thumb.custom_minimum_size = Vector2(amount, amount); thumb.image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		thumb.placeholder.text = plain(props.get("alt", props.get("title", ""))).left(1)
		thumb.add_theme_stylebox_override("panel", palette._box(palette.surface.lightened(0.06), palette.radius, 0)); thumb.load_source(plain(props.get("src", "")))
	_texts(row.get_node("Texts/Title") as Label, row.get_node("Texts/Subtitle") as Label, props, palette, bool(props.get("bold", false)) if props.get("bold") is bool else false)


static func _texts(title: Label, subtitle: Label, props: Dictionary, palette: OpenUITheme, bold: bool) -> void:
	title.text = plain(props.get("title", "")); title.add_theme_color_override("font_color", palette.ink)
	title.remove_theme_font_override("font")
	if bold: title.add_theme_font_override("font", bold_font(palette))
	title.add_theme_font_size_override("font_size", 15)
	subtitle.text = plain(props.get("subtitle", "")); subtitle.visible = not subtitle.text.is_empty()
	subtitle.add_theme_color_override("font_color", palette.muted); subtitle.add_theme_font_size_override("font_size", 13)


static func _update_metric(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	var value := control.get_node("Line/Value") as Label
	value.text = plain(props.get("value", "")); value.add_theme_font_override("font", bold_font(palette)); value.add_theme_font_size_override("font_size", 22); value.add_theme_color_override("font_color", palette.ink)
	var previous := control.get_node("Line/Previous") as OpenUITextComponents.StyledTextControl
	previous.text = plain(props.get("previousValue", "")); previous.visible = type_name == "MetricIndicatorWithStrikethrough" and not previous.text.is_empty()
	previous.add_theme_color_override("font_color", palette.muted); previous.add_theme_font_size_override("font_size", 15); previous.queue_redraw()
	var trend := control.get_node("Line/Trend") as Label
	var data: Variant = props.get("trend")
	trend.visible = data is Dictionary and (data.get("value") is float or data.get("value") is int)
	if trend.visible:
		var up := str(data.get("direction", "up")) != "down"
		var tone := palette.success if up else palette.danger
		trend.text = "%s%s%%" % ["+" if up else "-", plain(absf(float(data.value)))]  # ponytail: ASCII sign, the bundled fonts have no arrow glyphs
		trend.add_theme_color_override("font_color", tone); trend.add_theme_font_size_override("font_size", 13)
		var chip := palette._box(Color(tone, 0.16), 999, 0); chip.content_margin_left = 7; chip.content_margin_right = 7; chip.content_margin_top = 1; chip.content_margin_bottom = 1
		trend.add_theme_stylebox_override("normal", chip)
	var inline := type_name == "MetricIndicatorInline"
	var inline_sub := control.get_node("Line/InlineSubtext") as Label
	var below := control.get_node("Subtext") as Label
	var subtext := plain(props.get("subtext", ""))
	inline_sub.text = subtext; inline_sub.visible = inline and not subtext.is_empty()
	below.text = subtext; below.visible = not inline and not subtext.is_empty()
	for label in [inline_sub, below]: label.add_theme_color_override("font_color", palette.muted); label.add_theme_font_size_override("font_size", 13)


static func _update_card_item(item: CardItemControl, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	item.palette = palette
	var image_src := plain(props.get("bgImageSrc", ""))
	item.background.visible = not image_src.is_empty() or type_name == "VisualCardItem"
	item.shade.visible = item.background.visible
	if item.background.visible:
		item.background.image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		item.background.placeholder.text = plain(props.get("bgImageAlt", "")); item.background.placeholder.add_theme_color_override("font_color", palette.faint)
		item.background.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		item.background.load_source(image_src)
		item.shade.color = Color(0, 0, 0, 0.35 if type_name == "VisualCardItem" else 0.55)
	match type_name:
		"ContextCardItem":
			var title := item.box.get_node("Title") as Label
			var heading: Variant = props.get("title")
			title.visible = not heading is Dictionary
			title.text = plain(heading) if title.visible else ""
			title.add_theme_color_override("font_color", palette.muted if not item.background.visible else Color(1, 1, 1, 0.85)); title.add_theme_font_size_override("font_size", 13)
			var body := item.box.get_node("Body") as RichTextLabel
			_set_markdown(body, plain(props.get("body", "")), palette, 16, true, Color.WHITE if item.background.visible else palette.ink)
			body.visible = not plain(props.get("body", "")).is_empty()
		"VisualCardItem":
			var bottom := item.box.get_node("Bottom") as PanelContainer
			var shade := palette._box(Color(palette.background, 0.82), palette.radius, 10)
			bottom.add_theme_stylebox_override("panel", shade)
		"CompositeCardItem":
			var footer := item.box.get_node("Footer") as Control
			var data: Variant = props.get("footer")
			footer.visible = data is Dictionary and not (data as Dictionary).is_empty()
	item.restyle()


static func update_data_item(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	var item := control as DataItemControl
	if item == null: return
	var parts: Array[String] = []
	match type_name:
		"Series": parts = [plain(props.get("category", "")) + ":", ", ".join(_strings(props.get("values")))]
		"Slice": parts = [plain(props.get("category", "")) + ":", plain(props.get("value", ""))]
		"ScatterSeries": parts = [plain(props.get("name", "")), "(%d point%s)" % [(props.get("points", []) as Array).size(), "" if (props.get("points", []) as Array).size() == 1 else "s"] if props.get("points") is Array else ""]
		"Point": parts = ["(%s, %s)" % [plain(props.get("x", "")), plain(props.get("y", ""))]]
		"StepsItem": parts = [plain(props.get("title", "")), plain(props.get("details", ""))]
		"SelectItem", "RadioItem", "CheckBoxItem", "SwitchItem", "ChipItem": parts = ["•", plain(props.get("label", props.get("value", props.get("name", ""))))]
		"OptionCard": parts = ["•", plain(props.get("title", props.get("value", "")))]
		_: parts = [type_name]
	item.summary.text = " ".join(parts).strip_edges()
	item.summary.add_theme_color_override("font_color", palette.muted)


# ================================================================== small builders

static func _rich() -> RichTextLabel:
	var rich := RichTextLabel.new()
	rich.bbcode_enabled = true; rich.fit_content = true; rich.scroll_active = false; rich.selection_enabled = true
	rich.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rich.meta_clicked.connect(func(meta: Variant) -> void:
		var url := str(meta)
		if url.begins_with("http://") or url.begins_with("https://"): OS.shell_open(url))
	return rich


static func _set_markdown(rich: RichTextLabel, text: String, palette: OpenUITheme, font_size: int, heavy: bool, color := Color(0, 0, 0, 0)) -> void:
	var bbcode := OpenUIRichTextComponents.markdown_to_bbcode(text)
	rich.text = "[b]%s[/b]" % bbcode if heavy else bbcode
	rich.add_theme_color_override("default_color", color if color.a > 0.0 else palette.ink)
	for key in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]: rich.add_theme_font_size_override(key, font_size)
	rich.add_theme_font_override("bold_font", bold_font(palette))


static func _accent_box(palette: OpenUITheme, accent: Color) -> StyleBoxFlat:
	var box := palette._box(Color(accent, 0.1), palette.radius, 12)
	box.border_width_left = 4; box.border_color = accent
	box.content_margin_left = 14
	return box


static func _code_block() -> PanelContainer:
	var panel := PanelContainer.new(); panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new(); box.name = "Box"; panel.add_child(box)
	var header := HBoxContainer.new(); header.name = "Header"; box.add_child(header)
	var language := Label.new(); language.name = "Language"; language.size_flags_horizontal = Control.SIZE_EXPAND_FILL; language.add_theme_font_size_override("font_size", 12); header.add_child(language)
	var copy := Button.new(); copy.name = "Copy"; copy.text = "Copy"; copy.flat = true; copy.icon = icon_texture("clipboard-list"); header.add_child(copy)
	var edit := TextEdit.new(); edit.name = "Code"; edit.editable = false; edit.scroll_fit_content_height = true; edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL; edit.context_menu_enabled = true; edit.add_theme_stylebox_override("normal", StyleBoxEmpty.new()); edit.add_theme_stylebox_override("read_only", StyleBoxEmpty.new()); edit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var mono := SystemFont.new(); mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Noto Sans Mono", "monospace"]); edit.add_theme_font_override("font", mono); edit.add_theme_font_size_override("font_size", 14)
	box.add_child(edit)
	copy.pressed.connect(func() -> void: DisplayServer.clipboard_set(edit.text); copy.text = "Copied")
	return panel


static func _highlighter(palette: OpenUITheme) -> CodeHighlighter:
	var highlighter := CodeHighlighter.new()
	highlighter.number_color = palette.chart4.lightened(0.15)
	highlighter.symbol_color = palette.muted
	highlighter.function_color = palette.chart3.lightened(0.2)
	highlighter.member_variable_color = palette.ink
	for keyword in ["const", "let", "var", "function", "return", "if", "else", "for", "while", "import", "from", "export", "class", "def", "func", "extends", "new", "async", "await", "try", "catch", "throw", "in", "of", "and", "or", "not", "true", "false", "null", "None", "True", "False", "self", "this", "fn", "pub", "struct", "enum", "match", "type", "interface", "select", "SELECT", "FROM", "WHERE", "GROUP", "BY", "ORDER", "JOIN", "static", "void", "int", "float", "string", "bool"]:
		highlighter.add_keyword_color(keyword, palette.chart1)
	highlighter.add_color_region("\"", "\"", palette.chart2.lightened(0.1))
	highlighter.add_color_region("'", "'", palette.chart2.lightened(0.1))
	highlighter.add_color_region("`", "`", palette.chart2.lightened(0.1))
	highlighter.add_color_region("//", "", palette.faint, true)
	highlighter.add_color_region("#", "", palette.faint, true)
	return highlighter


# ================================================================== shared helpers (also used by inputs and charts)

static func surface_box(palette: OpenUITheme, variant: String) -> StyleBox:
	match variant:
		"clear":
			var empty := StyleBoxEmpty.new()
			return empty
		"sunk":
			var sunk := palette._box(palette.background.lerp(palette.surface, 0.35), palette.radius, 14)
			sunk.set_border_width_all(1); sunk.border_color = Color(palette.faint, 0.18)
			return sunk
	var card := palette.card_box(false)
	card.content_margin_left = 16; card.content_margin_right = 16; card.content_margin_top = 14; card.content_margin_bottom = 14
	return card


static func variant_color(palette: OpenUITheme, variant: String) -> Color:
	match variant:
		"info": return palette.info
		"success": return palette.success
		"warning": return palette.warning
		"danger", "error": return palette.danger
	return palette.muted


static func gap_px(value: Variant, fallback: int) -> int:
	if value is float or value is int: return clampi(int(value), 0, 64)
	if value is String and GAPS.has(value): return GAPS[value]
	return fallback


static func plain(value: Variant) -> String:
	if value == null: return ""
	if value is float and is_equal_approx(value, roundf(value)) and absf(value) < 1e15: return str(int(value))
	if value is Dictionary and value.has("props"): return plain(value.props.get("text", value.props.get("value", value.props.get("label", ""))))
	return str(value)


static func number(value: Variant, fallback: float) -> float:
	if value is float or value is int: return float(value)
	if value is String and str(value).is_valid_float(): return str(value).to_float()
	return fallback


static func component_props(value: Variant) -> Dictionary:
	if value is Dictionary:
		if value.has("props") and value.props is Dictionary: return value.props
		return value
	return {}


## Props of every component in a list (SelectItem, Series, TabItem, ...); other values are skipped.
static func item_props(value: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if value is Array:
		for item in value:
			if item is Dictionary and item.has("props") and item.props is Dictionary: result.append(item.props)
	return result


static func card_title(props: Dictionary) -> String:
	for key in ["title", "header", "lhs", "top", "body"]:
		var value: Variant = props.get(key)
		if value is String: return value
		if value is Dictionary and value.has("props"):
			var nested: Dictionary = value.props
			for field in ["title", "value", "text"]:
				if nested.get(field) is String: return nested[field]
	return ""


## Upstream's withItemContext: a card's click adds "Selected item: {...}" to the block action's
## ToAssistant context; other steps stay as they are.
static func with_item_context(plan: Variant, context: Dictionary) -> Variant:
	if not plan is Dictionary or not plan.has("actions"): return plan
	var copy: Dictionary = plan.duplicate(true)
	var clean := {}
	for key in context:
		if context[key] != null: clean[key] = context[key]
	var suffix := "Selected item: " + JSON.stringify(clean)
	for step in copy.actions:
		if step is Dictionary and str(step.get("action", "")) == "ToAssistant":
			var args: Array = step.get("args", [])
			if args.is_empty(): args.append("")
			if args.size() < 2 or args[1] == null: args.resize(2); args[1] = suffix
			else: args[1] = (args[1] if args[1] is String else JSON.stringify(args[1])) + "\n" + suffix
			step.args = args
	return copy


static func icon_texture(icon_name: String, category := "") -> Texture2D:
	var candidates: Array[String] = [icon_name.strip_edges().to_lower()]
	var fallback := str(CATEGORY_ICONS.get(category.strip_edges().to_lower(), ""))
	if not fallback.is_empty(): candidates.append(fallback)
	candidates.append("circle-dot")
	for candidate in candidates:
		var path := "res://addons/openui/icons/%s.svg" % candidate
		if not candidate.is_empty() and ResourceLoader.exists(path): return load(path) as Texture2D
	return null


## Texture of an Icon component value (a nested `Icon(name, category)`).
static func nested_icon(value: Variant) -> Texture2D:
	if value is Dictionary and value.has("props"):
		var props: Dictionary = value.props
		if not plain(props.get("name", "")).is_empty(): return icon_texture(plain(props.name), plain(props.get("category", "")))
	return null


static func local_texture(src: String) -> Texture2D:
	return load(src) as Texture2D if src.begins_with("res://") and ResourceLoader.exists(src) else null


static func bold_font(palette: OpenUITheme) -> Font:
	if palette.bold_font != null: return palette.bold_font
	var base: Font = palette.body_font if palette.body_font != null else ThemeDB.fallback_font
	if not _bold_cache.has(base):
		var bold := FontVariation.new(); bold.base_font = base; bold.variation_embolden = 0.65
		_bold_cache[base] = bold
	return _bold_cache[base]


static func tabular_font(palette: OpenUITheme) -> Font:
	var base: Font = palette.body_font if palette.body_font != null else ThemeDB.fallback_font
	if not _tabular_cache.has(base):
		var tabular := FontVariation.new(); tabular.base_font = base; tabular.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
		_tabular_cache[base] = tabular
	return _tabular_cache[base]


static func bold_tabular_font(palette: OpenUITheme) -> Font:
	var tabular := tabular_font(palette).duplicate() as FontVariation
	tabular.base_font = bold_font(palette)
	return tabular


static func _strings(value: Variant) -> Array[String]:
	var result: Array[String] = []
	if value is Array:
		for item in value: result.append(plain(item))
	return result
