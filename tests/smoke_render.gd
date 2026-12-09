extends SceneTree


func _initialize() -> void:
	var view := OpenUIView.new()
	view.reveal_pacing = false
	root.add_child(view)
	var sample := FileAccess.get_file_as_string("res://examples/basic_2d/sample_shop.oui")
	var count := 0
	var identities := {}
	for offset in range(0, sample.length(), 20):
		view.push(sample.substr(offset, 20))
		var next_count := view.rendered_node_count()
		assert(next_count >= count, "node count shrank while streaming")
		count = next_count
		for id in ["root", "goldText", "card1", "card2", "card3"]:
			var node := view.statement_node(id)
			if node == null: continue
			if identities.has(id): assert(identities[id] == node, "%s lost identity" % id)
			else: identities[id] = node
	view.end_stream()
	assert(view.last_result.get("errors", []).is_empty(), "render ended with errors")
	assert(view.rendered_node_count() >= 13, "sample did not mount all components")
	var form := OpenUIView.new()
	form.library = OpenUIComponentRegistry.from_file("res://tests/fixtures/library.json")
	form.reveal_pacing = false
	root.add_child(form)
	var events: Array[Dictionary] = []
	form.action.connect(func(event: Dictionary) -> void: events.append(event))
	form.set_program('root = Stack([Form("contact", [email, send])])\nemail = Input("email", "Email", null, {required: true})\nsend = Button("Send", @ToAssistant("Send"))')
	(form.statement_node("send") as Button).pressed.emit()
	assert(events.is_empty(), "invalid form submitted")
	var input := OpenUIInputComponents.field(form.statement_node("email")) as LineEdit
	input.text_changed.emit("a@b.co")
	(form.statement_node("send") as Button).pressed.emit()
	assert(events.size() == 1, "valid form did not submit")
	# A state used before its `$x = ...` line streams in must still get that default.
	var late := OpenUIView.new()
	late.reveal_pacing = false
	root.add_child(late)
	var late_src := 'root = Col([Timer($seconds, "t")])\n$seconds = 90'
	for offset in range(0, late_src.length(), 7): late.push(late_src.substr(offset, 7))
	late.end_stream()
	var clocks := root.find_children("Clock", "", true, false)
	assert(not clocks.is_empty() and (clocks[0] as Label).text == "01:30", "late state default was lost")
	print("smoke: OK")
	quit(0)
