extends SceneTree

## OpenUI default library coverage: every component of default.spec.json renders a non-empty native
## Control tree from a program with typical props; the upstream prompt examples render without errors;
## a multi-component program streamed in random chunks ends in the same tree as a one-shot parse; and
## the interactive pieces (Button action, Form validation, Tabs, Accordion, Modal, card click, inputs)
## do what upstream does.

const SPEC := "res://addons/openui/library/default.spec.json"
const SHOWCASE := "res://examples/default_library/showcase.oui"
const EXAMPLES := "res://tests/fixtures/default_library_examples.json"

## One program per component; `x` is the component under test.
const PROGRAMS := {
	"Stack": 'x = Stack([TextContent("a"), TextContent("b")], "row", "l", "center", "between", true)',
	"Tabs": 'x = Tabs([TabItem("a", "Alpha", [TextContent("first")]), TabItem("b", "Beta", [TextContent("second")])])',
	"TabItem": 'x = TabItem("a", "Alpha", [TextContent("tab body")])',
	"Accordion": 'x = Accordion([AccordionItem("q1", "Question one", [TextContent("answer one")]), AccordionItem("q2", "Question two", [TextContent("answer two")])])',
	"AccordionItem": 'x = AccordionItem("q1", "Question", [TextContent("answer")])',
	"Steps": 'x = Steps([StepsItem("Install", "Copy the addon"), StepsItem("Enable", "Turn on the plugin")])',
	"StepsItem": 'x = StepsItem("Install", "Copy the addon")',
	"Carousel": 'x = Carousel([[TextContent("slide one")], [TextContent("slide two")]], "card")',
	"Separator": 'x = Separator("horizontal")',
	"Modal": '$open = true\nx = Modal("Edit item", $open, [TextContent("inside the modal")], "md")',
	"Card": 'x = Card([CardHeader("Title", "Sub"), TextContent("body")], "card")',
	"CardHeader": 'x = CardHeader("Revenue", "Last 30 days")',
	"TextContent": 'x = TextContent("Some **bold** text", "large-heavy")',
	"MarkDownRenderer": 'x = MarkDownRenderer("# Heading\\n- one\\n- two", "card")',
	"Callout": 'x = Callout("info", "Note", "Callouts support *markdown*.")',
	"TextCallout": 'x = TextCallout("warning", "Careful", "This is a text callout")',
	"Image": 'x = Image("A launcher thumbnail", "res://examples/launcher/thumbs/paper.jpg")',
	"ImageBlock": 'x = ImageBlock("res://examples/launcher/thumbs/scifi.jpg", "Sci-fi")',
	"ImageGallery": 'x = ImageGallery([{src: "res://examples/launcher/thumbs/paper.jpg", alt: "Paper"}, {src: "res://examples/launcher/thumbs/dungeon.jpg", alt: "Dungeon", details: "Torch lit"}])',
	"CodeBlock": 'x = CodeBlock("gdscript", "func _ready() -> void:\\n\\tprint(\\"hi\\")")',
	"InlineHeader": 'x = InlineHeader("This Month", "Key account metrics")',
	"Table": 'x = Table([Col("Language", ["Python", "Go"]), Col("Users", [15.7, 5.2], "number"), Col("Status", [Tag("hot", null, "sm", "success"), Tag("calm")])])',
	"Col": 'x = Col("Language", ["Python", "Go"])',
	"EditableTable": 'x = EditableTable("roster", [{type: "text", key: "name", header: "Name"}, {type: "select", key: "role", header: "Role", options: [{value: "eng", label: "Engineering"}]}, {type: "date-single", key: "start", header: "Start"}], [{id: "1", values: ["Alex", "eng", "2024-01-15"]}])',
	"BarChart": 'x = BarChart(["Oct", "Nov"], [Series("A", [1, 2]), Series("B", [3, 1])], "stacked", "Month", "Units")',
	"LineChart": 'x = LineChart(["Mon", "Tue", "Wed"], [Series("Views", [3, 5, 4])], "natural")',
	"AreaChart": 'x = AreaChart(["Mon", "Tue", "Wed"], [Series("Load", [3, 5, 4])], "step")',
	"RadarChart": 'x = RadarChart(["Speed", "Power", "Range"], [Series("Ship", [3, 5, 4])])',
	"HorizontalBarChart": 'x = HorizontalBarChart(["Python", "JavaScript"], [Series("Users", [15, 14])])',
	"Series": 'x = Series("Product A", [120, 150])',
	"PieChart": 'x = PieChart(["Low", "High"], [3, 5], "donut", "semiCircular")',
	"RadialChart": 'x = RadialChart(["Done", "Open"], [7, 3])',
	"SingleStackedBarChart": 'x = SingleStackedBarChart(["Rent", "Food", "Fun"], [1200, 400, 150])',
	"Slice": 'x = Slice("Rent", 1200)',
	"ScatterChart": 'x = ScatterChart([ScatterSeries("Group A", [Point(1, 2), Point(3, 4, 2)])], "Weight", "Height")',
	"ScatterSeries": 'x = ScatterSeries("Group A", [Point(1, 2)])',
	"Point": 'x = Point(1, 2, 3)',
	"Form": 'x = Form("contact", Buttons([Button("Send", @ToAssistant("Send"))]), [FormControl("Name", Input("name", "Your name"))])',
	"FormControl": 'x = FormControl("Name", Input("name", "Your name"), "As on your passport")',
	"Label": 'x = Label("Field label")',
	"Input": 'x = Input("email", "you@example.com", "email", {required: true, email: true})',
	"TextArea": 'x = TextArea("message", "Tell us more", 4)',
	"Select": 'x = Select("country", [SelectItem("us", "United States"), SelectItem("de", "Germany")], "Choose")',
	"SelectItem": 'x = SelectItem("us", "United States")',
	"DatePicker": 'x = DatePicker("trip", "range")',
	"Slider": 'x = Slider("volume", "discrete", 0, 10, 1, [4], "Volume")',
	"CheckBoxGroup": 'x = CheckBoxGroup("toppings", [CheckBoxItem("Cheese", "Extra cheese", "cheese", true), CheckBoxItem("Olives", "Black olives", "olives")])',
	"CheckBoxItem": 'x = CheckBoxItem("Cheese", "Extra cheese", "cheese")',
	"RadioGroup": 'x = RadioGroup("size", [RadioItem("Small", "8 inch", "s"), RadioItem("Large", "14 inch", "l")], "s")',
	"RadioItem": 'x = RadioItem("Small", "8 inch", "s")',
	"SwitchGroup": 'x = SwitchGroup("notify", [SwitchItem("Email", "Daily digest", "email", true), SwitchItem("SMS", null, "sms")], "card")',
	"SwitchItem": 'x = SwitchItem("Email", "Daily digest", "email")',
	"ChipItem": 'x = ChipItem("figma", "Figma", Icon("figma", "design"))',
	"Chips": 'x = Chips("tools", "multiple", [ChipItem("figma", "Figma", Icon("figma", "design")), ChipItem("slack", "Slack")])',
	"OptionCard": 'x = OptionCard("focus", "Deep Focus", "Long blocks", Icon("target", "tools"))',
	"OptionCards": 'x = OptionCards("style", "single", [OptionCard("focus", "Deep Focus", "Long blocks", Icon("target", "tools")), OptionCard("collab", "Collaborative")])',
	"Button": 'x = Button("Save", @ToAssistant("Save"), "primary", "normal", "large")',
	"Buttons": 'x = Buttons([Button("Yes"), Button("No", null, "secondary")], "row")',
	"IconButton": 'x = IconButton("Settings", Icon("settings", "tools"), @ToAssistant("Open settings"), "secondary", "medium", "circle")',
	"TagBlock": 'x = TagBlock(["godot", "openui", "native"], "md")',
	"Tag": 'x = Tag("Shipped", Icon("rocket", "travel"), "md", "success")',
	"Icon": 'x = Icon("not-a-real-icon", "finance")',
	"EntityList": 'x = EntityList([{left: "Subtotal", right: "$40", rightVariant: "number"}], "default", {left: "Item", right: "Price"}, {left: "Total", right: "$44"})',
	"ListBlock": 'x = ListBlock([ListItem("First", "One"), ListItem("Second", "Two", null, "Open", @ToAssistant("Open second"))], "number")',
	"ListItem": 'x = ListItem("First", "Subtitle")',
	"Text": 'x = Text("number", "1,204", "+3.4%", "metric")',
	"BoldText": 'x = BoldText("number", "$48,200", "+8.1%", "metric", "lg")',
	"IconText": 'x = IconText(Icon("users", "people"), "info", "m", "Active Users", "This month", true, "horizontal")',
	"ImageText": 'x = ImageText("res://examples/launcher/thumbs/paper.jpg", "Paper", "Paper theme", "Printed card look")',
	"ImageTextLarge": 'x = ImageTextLarge("res://examples/launcher/thumbs/dungeon.jpg", "Dungeon", "Dungeon theme", "Stitched leather")',
	"MetricIndicatorInline": 'x = MetricIndicatorInline("2,410 units", "Sold this month", {direction: "up", value: 12})',
	"MetricIndicatorWithStrikethrough": 'x = MetricIndicatorWithStrikethrough("$29", "Launch price", "$39", {direction: "down", value: 25})',
	"SnippetCardItem": 'x = SnippetCardItem("rev", IconText(Icon("dollar-sign"), "neutral", "m", "Revenue"), BoldText("number", "$48k"))',
	"SnippetCardBlock": 'x = SnippetCardBlock([SnippetCardItem("a", IconText(Icon("users"), "neutral", "m", "Users"), Text("text", "1,204")), SnippetCardItem("b", IconText(Icon("clock"), "neutral", "m", "Uptime"), Text("text", "99.9%"))])',
	"OverviewCardItem": 'x = OverviewCardItem("a", Text("text", "Orders"), MetricIndicatorInline("312", "today"))',
	"OverviewCardBlock": 'x = OverviewCardBlock([OverviewCardItem("a", Text("text", "Orders"), MetricIndicatorInline("312")), OverviewCardItem("b", Text("text", "Refunds"), MetricIndicatorInline("4"))], "carousel")',
	"ContextCardItem": 'x = ContextCardItem("a", "Context", "**Bold** body", "gray")',
	"ContextCardBlock": 'x = ContextCardBlock([ContextCardItem("a", Tag("New", null, "sm", "info"), "First body"), ContextCardItem("b", "Plain", "Second body")])',
	"CompositeCardItem": 'x = CompositeCardItem("p", IconText(Icon("package"), "neutral", "m", "Widget"), [MetricIndicatorInline("2,410 units")], {price: BoldText("text", "$29"), button: Button("View", @ToAssistant("View"), "secondary")})',
	"CompositeCardBlock": 'x = CompositeCardBlock([CompositeCardItem("p1", Text("text", "One"), [TagBlock(["a"])]), CompositeCardItem("p2", Text("text", "Two"), [TagBlock(["b"])])])',
	"VisualCardItem": 'x = VisualCardItem(BoldText("text", "Paper"), "v1", "res://examples/launcher/thumbs/paper.jpg", Tag("Theme"))',
	"VisualCardBlock": 'x = VisualCardBlock([VisualCardItem(BoldText("text", "Paper"), "v1", "res://examples/launcher/thumbs/paper.jpg"), VisualCardItem(BoldText("text", "Sci-fi"), "v2", "res://examples/launcher/thumbs/scifi.jpg")])',
}

var _failures: Array[String] = []
var _events: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var registry := OpenUIComponentRegistry.named("default")
	var names: Array = registry.spec.get("schema", {}).get("properties", {}).keys()
	_check(names.size() == 82, "default.spec.json lists 82 components, got %d" % names.size())
	_check(registry.default_library, "default spec selects the default renderers")
	var rendered := 0
	for component in names:
		_check(registry.has_renderer(component), "no renderer: " + component)
		_check(PROGRAMS.has(component), "no coverage program: " + component)
		if PROGRAMS.has(component) and await _render_component(component): rendered += 1
	print("default library components: %d/%d render a non-empty native tree" % [rendered, names.size()])
	await _examples()
	await _streaming()
	await _interactions()
	for failure in _failures: print("FAIL " + failure)
	print("default library smoke: %s" % ("OK" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)


func _view() -> OpenUIView:
	var view := OpenUIView.new()
	view.library_preset = "default"
	view.reveal_pacing = false
	view.size = Vector2(960, 720)
	root.add_child(view)
	view.action.connect(func(event: Dictionary) -> void: _events.append(event))
	return view


func _render_component(component: String) -> bool:
	var view := _view()
	var result := view.set_program("root = Stack([x])\n" + str(PROGRAMS[component]))
	await process_frame
	await process_frame
	var ok := true
	if not (result.get("errors", []) as Array).is_empty(): ok = _check(false, "%s: errors %s" % [component, JSON.stringify(result.errors)])
	var node := view.statement_node("x")
	if node == null: ok = _check(false, component + ": no node")
	elif str(node.get_meta("openui_type", "")) != component: ok = _check(false, "%s: node type %s" % [component, node.get_meta("openui_type", "")])
	elif _content_score(node) == 0: ok = _check(false, component + ": empty control tree")
	if _has_unsupported(view): ok = _check(false, component + ": unsupported placeholder")
	view.free()
	return ok


## Counts the things a user can see or use under node: text, images, drawn charts and native editors.
func _content_score(node: Node) -> int:
	var score := 0
	if node is Label and not (node as Label).text.strip_edges().is_empty(): score += 1
	elif node is RichTextLabel and not (node as RichTextLabel).get_parsed_text().strip_edges().is_empty(): score += 1
	elif node is Button and (not (node as Button).text.is_empty() or (node as Button).icon != null): score += 1
	elif node is TextureRect and (node as TextureRect).texture != null: score += 1
	elif node is LineEdit or node is TextEdit or node is Range or node is OptionButton: score += 1
	elif node is OpenUIDefaultCharts.ChartView: score += 1
	elif node is OpenUIDefaultComponents.SeparatorControl: score += 1
	for child in node.get_children(): score += _content_score(child)
	return score


func _has_unsupported(view: OpenUIView) -> bool:
	for label in view.find_children("*", "Label", true, false):
		if (label as Label).text.begins_with("Unsupported OpenUI component"): return true
	return false


func _examples() -> void:
	var corpus: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLES))
	var passed := 0
	for example in corpus.examples:
		var view := _view()
		var result := view.set_program(str(example.program))
		await process_frame
		var ok := (result.get("errors", []) as Array).is_empty() and not _has_unsupported(view) and view.rendered_node_count() > 3 and _content_score(view) > 3
		if ok: passed += 1
		else: _check(false, "upstream example %s: errors %s, nodes %d" % [example.title, JSON.stringify(result.get("errors", [])), view.rendered_node_count()])
		view.free()
	print("upstream default-library examples: %d/%d render" % [passed, corpus.examples.size()])


func _streaming() -> void:
	var sources: Array[String] = [FileAccess.get_file_as_string(SHOWCASE)]
	var corpus: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLES))
	for example in corpus.examples: sources.append(str(example.program))
	var streams := 0
	for source in sources:
		var reference := _view()
		reference.set_program(source)
		await process_frame
		var expected := _signature(reference, reference)
		reference.free()
		for seed in 4:
			var view := _view()
			var rng := RandomNumberGenerator.new(); rng.seed = 7919 * (seed + 1) + source.length()
			var offset := 0
			while offset < source.length():
				var chunk := source.substr(offset, 1 if seed == 0 and source.length() < 4000 else rng.randi_range(1, 64))
				offset += chunk.length()
				view.push(chunk)
			view.end_stream()
			await process_frame
			streams += 1
			var actual := _signature(view, view)
			if not _same(actual, expected): _check(false, "stream seed %d differs from the one-shot parse:\n  streamed %s\n  parsed   %s" % [seed, JSON.stringify(actual).left(600), JSON.stringify(expected).left(600)])
			view.free()
	print("default-library streaming: %d random-chunk streams match the one-shot parse" % streams)


## Managed nodes (type, props, children) plus the text of their own native parts.
func _signature(view: OpenUIView, node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child.has_meta("openui_managed"):
			if not (child as Control).visible: continue
			out.append({"type": child.get_meta("openui_type"), "props": view.call("_resolve_bindings", child.get_meta("openui_props")), "text": _own_text(child), "children": _signature(view, child)})
		else:
			out.append_array(_signature(view, child))
	return out


func _own_text(node: Node) -> String:
	var parts: Array[String] = []
	for child in node.get_children():
		if child.has_meta("openui_managed"): continue
		if child is Label: parts.append((child as Label).text)
		elif child is Button: parts.append((child as Button).text)
		elif child is RichTextLabel: parts.append((child as RichTextLabel).get_parsed_text())
		parts.append(_own_text(child))
	return "|".join(parts)


func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float): return float(a) == float(b)
	if typeof(a) != typeof(b): return false
	if a is Array:
		if a.size() != b.size(): return false
		for i in a.size():
			if not _same(a[i], b[i]): return false
		return true
	if a is Dictionary:
		if a.size() != b.size(): return false
		for key in a:
			if not b.has(key) or not _same(a[key], b[key]): return false
		return true
	return a == b


func _interactions() -> void:
	# Form: required rules block the submit and show a message; a valid form sends its state.
	var view := _view()
	view.set_program('root = Stack([form])\nform = Form("contact", btns, [nameField, emailField])\nnameField = FormControl("Name", Input("name", "Your name", "text", {required: true}))\nemailField = FormControl("Email", Input("email", "you@example.com", "email", {required: true, email: true}))\nbtns = Buttons([Button("Submit", @ToAssistant("Submit contact"), "primary")])')
	await process_frame
	var submit := _find_button(view, "Submit")
	_events.clear()
	submit.pressed.emit()
	_check(_events.is_empty(), "form with empty required fields must not submit")
	var errors := 0
	for label in view.find_children("Error", "Label", true, false): if (label as Label).visible: errors += 1
	_check(errors == 2, "both required fields show an error, got %d" % errors)
	var inputs := view.find_children("Field", "LineEdit", true, false)
	(inputs[0] as LineEdit).text = "Ada"; (inputs[0] as LineEdit).text_changed.emit("Ada")
	(inputs[1] as LineEdit).text = "ada@example.com"; (inputs[1] as LineEdit).text_changed.emit("ada@example.com")
	await process_frame
	submit.pressed.emit()
	_check(_events.size() == 1, "valid form fires one action")
	if _events.size() == 1:
		var event: Dictionary = _events[0]
		_check(event.type == "continue_conversation" and event.humanFriendlyMessage == "Submit contact", "action is the ToAssistant step")
		_check(event.formName == "contact" and event.formState.contact.name.value == "Ada" and event.formState.contact.email.value == "ada@example.com", "form state carries the field values: " + JSON.stringify(event.formState))
	view.free()

	# Bound inputs, Tabs, Accordion, Modal and a card block click.
	view = _view()
	view.set_program('$open = false\nroot = Stack([tabs, acc, chips, openBtn, modal, cards])\ntabs = Tabs([TabItem("a", "Alpha", [TextContent("first tab")]), TabItem("b", "Beta", [TextContent("second tab")])])\nacc = Accordion([AccordionItem("x", "One", [TextContent("one body")]), AccordionItem("y", "Two", [TextContent("two body")])])\nchips = Chips("tools", "multiple", [ChipItem("figma", "Figma"), ChipItem("slack", "Slack")], null, "figma")\nopenBtn = Button("Open", @Set($open, true))\nmodal = Modal("Details", $open, [TextContent("modal body")])\ncards = ContextCardBlock([ContextCardItem("c1", "First", "Body one"), ContextCardItem("c2", "Second", "Body two")], "grid", true, @ToAssistant("Tell me more"))')
	await process_frame
	await process_frame
	var tabs := view.statement_node("tabs") as OpenUIDefaultComponents.TabsControl
	var pages := tabs.pages.get_children()
	_check((pages[0] as OpenUIDefaultComponents.TabItemControl).body.visible and not (pages[1] as OpenUIDefaultComponents.TabItemControl).body.visible, "first tab open by default")
	(tabs.bar.get_child(1) as Button).pressed.emit()
	_check(not (pages[0] as OpenUIDefaultComponents.TabItemControl).body.visible and (pages[1] as OpenUIDefaultComponents.TabItemControl).body.visible, "clicking a tab switches the page")
	var acc := view.statement_node("acc") as OpenUIDefaultComponents.AccordionControl
	var items := acc.list.get_children()
	_check((items[0] as OpenUIDefaultComponents.AccordionItemControl).margin.visible and not (items[1] as OpenUIDefaultComponents.AccordionItemControl).margin.visible, "accordion opens the first item")
	(items[1] as OpenUIDefaultComponents.AccordionItemControl).header.pressed.emit()
	_check(not (items[0] as OpenUIDefaultComponents.AccordionItemControl).margin.visible and (items[1] as OpenUIDefaultComponents.AccordionItemControl).margin.visible, "accordion is single-open")
	# Chips store their selection under `name`: the default hydrates it, then a click adds to it.
	await process_frame
	var fields: Dictionary = view.get("_page_fields")
	_check(fields.get("tools", {}).get("value") == ["figma"], "chips default hydrates the field: %s" % [fields])
	var chips := view.statement_node("chips") as OpenUIDefaultInputs.SelectionControl
	chips.tiles[1].pressed.emit()
	await process_frame
	_check(fields.get("tools", {}).get("value") == ["figma", "slack"] and fields.tools.componentType == "Chips", "chip click updates the field: %s" % [fields])
	var modal := view.statement_node("modal") as OpenUIDefaultComponents.ModalControl
	_check(not modal.is_open(), "modal starts closed")
	_find_button(view, "Open").pressed.emit()
	await process_frame
	_check(modal.is_open() and view.state_snapshot().get("$open") == true, "@Set opens the modal")
	modal.close.pressed.emit()
	await process_frame
	_check(not modal.is_open() and view.state_snapshot().get("$open") == false, "close writes $open = false")
	_events.clear()
	var card := (view.statement_node("cards") as OpenUIDefaultComponents.CardBlockControl).grid.get_child(1) as OpenUIDefaultComponents.CardItemControl
	var click := InputEventMouseButton.new(); click.button_index = MOUSE_BUTTON_LEFT; click.pressed = false; click.global_position = card.get_global_rect().get_center()
	card._gui_input(click)
	_check(_events.size() == 1 and str(_events[0].params.get("context", "")).contains("\"itemId\":\"c2\""), "card click sends the block action with item context: %s" % [JSON.stringify(_events)])
	view.free()


func _find_button(view: OpenUIView, text: String) -> Button:
	for button in view.find_children("*", "Button", true, false):
		if (button as Button).text == text: return button
	_check(false, "no button " + text)
	return Button.new()


func _check(condition: bool, message: String) -> bool:
	if not condition: _failures.append(message)
	return condition
