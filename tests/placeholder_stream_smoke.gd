extends SceneTree

## Pending-reference placeholders while streaming (OpenUIView and OpenUIWorldView).
## Each fixture is streamed one character at a time. After every push, every rendered statement's
## component-children arguments must read, in order, as the real child nodes plus one placeholder
## for each entry that has not rendered yet: never an empty gap where a child will land. When a
## reference resolves, its node takes the placeholder's slot (same host, same index). A control
## rendered early keeps its instance and keyboard focus while the rest streams in. end_stream()
## leaves no placeholder and the same tree as a one-shot parse.

const DASHBOARD := """root = Col([title, kpis, Card([Text("Notes"), notes]), chart, table, save])
title = Title("Quarterly sales", "lg")
kpis = Grid([revenue, orders, churn], 3)
revenue = Card([Text("Revenue"), Title("$12k", "2xl")])
orders = Card([Text("Orders"), Title("318", "2xl")])
churn = Card([Text("Churn"), Title("2.1%", "2xl")])
chart = Chart("bar", [{m: "Jan", v: 4}, {m: "Feb", v: 6}, {m: "Mar", v: 5}], "m", ["v"])
table = Table(["Item", "Qty"], [["Sword", 2], ["Shield", 1]])
save = Button("Save")
notes = Text("Ship on Friday.")"""

const WORLD_FIXTURES := [
	"res://addons/openui_world/recordings/smoke_world.oui",
	"res://examples/adventure/recordings/beat-2.oui",
]

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_panel("intelligent_ui dashboard", "", DASHBOARD, true)
	await _check_panel("default library showcase", "default",
		FileAccess.get_file_as_string("res://examples/default_library/showcase.oui"), false)
	for path in WORLD_FIXTURES: await _check_world(path)
	if failures.is_empty():
		print("placeholder_stream_smoke: OK")
		quit(0)
	else:
		for failure in failures.slice(0, 20): print("FAIL " + failure)
		print("placeholder_stream_smoke: %d failure(s)" % failures.size())
		quit(1)


# --- panels -----------------------------------------------------------------------------------

func _check_panel(label: String, preset: String, source: String, check_focus: bool) -> void:
	var view := OpenUIView.new()
	if not preset.is_empty(): view.library_preset = preset
	view.reveal_pacing = false
	view.size = Vector2(900, 1400)
	root.add_child(view)
	var shown := 0
	var last_slot := {} # ref -> [host, index] of its placeholder on the previous push
	var title_node: Control = null
	var focused: Control = null
	for i in source.length():
		view.push(source[i])
		var slots := _panel_slots(view)
		shown = maxi(shown, view.placeholder_count())
		for problem in slots.problems: failures.append("%s @%d: %s" % [label, i, problem])
		# a reference that just rendered sits where its placeholder was
		for ref in last_slot.keys():
			var node := view.statement_node(ref)
			if node == null or not node.visible or slots.placeholders.has(ref): continue
			var was: Array = last_slot[ref]
			if node.get_parent() != was[0] or node.get_index() != was[1]:
				failures.append("%s @%d: %s rendered at %s#%d, its placeholder was at %s#%d" % [
					label, i, ref, node.get_parent().name, node.get_index(), (was[0] as Node).name, was[1]])
			last_slot.erase(ref)
		for ref in slots.placeholders:
			# a name held in two places at once (a self-reference while typing) has no single slot
			if (slots.placeholders[ref] as Array).size() != 1: continue
			var already := view.statement_node(ref)
			if already != null and already.visible: continue # rendered elsewhere; this is another use
			var placeholder: Control = slots.placeholders[ref][0]
			last_slot[ref] = [placeholder.get_parent(), placeholder.get_index()]
		if check_focus:
			if title_node == null and view.statement_node("title") != null and source.substr(0, i + 1).ends_with("\n") \
					and source.substr(0, i + 1).contains("title = Title"):
				title_node = view.statement_node("title")
				focused = Control.new()
				focused.focus_mode = Control.FOCUS_ALL
				title_node.add_child(focused)
				focused.grab_focus()
			if title_node != null and view.statement_node("title") != title_node:
				failures.append("%s @%d: the title node was rebuilt while streaming" % [label, i])
				title_node = view.statement_node("title")
	if shown == 0: failures.append(label + ": no placeholder was ever shown")
	if check_focus:
		if focused == null: failures.append(label + ": focus probe never attached")
		elif root.get_viewport().gui_get_focus_owner() != focused:
			failures.append(label + ": focus moved while the answer streamed")
	var streamed := view.end_stream()
	await process_frame
	if view.placeholder_count() != 0: failures.append(label + ": placeholders left after end_stream()")
	for node in view.find_children("*", "Control", true, false):
		if node.has_meta(OpenUIPlaceholder.META) and not node.is_queued_for_deletion():
			failures.append(label + ": a placeholder node is still in the tree")
			break
	var oneshot := OpenUIView.new()
	if not preset.is_empty(): oneshot.library_preset = preset
	root.add_child(oneshot)
	var batch := oneshot.set_program(source)
	if JSON.stringify(streamed.get("root")) != JSON.stringify(batch.get("root")):
		failures.append(label + ": streamed root differs from the one-shot parse")
	print("%s: %d pushes, up to %d placeholders at once" % [label, source.length(), shown])
	view.queue_free()
	oneshot.queue_free()
	await process_frame


## For every rendered statement whose expression is a component call, compares its host's visible
## children with the argument entries: rendered entries are managed nodes in order, the others are
## placeholders. Returns {problems, placeholders: ref -> node}.
func _panel_slots(view: OpenUIView) -> Dictionary:
	var problems: Array[String] = []
	var placeholders := {}
	var program: OpenUIProgram = view._program
	for id in view.last_result.get("statements", []):
		var control := view.statement_node(str(id))
		if control == null or not control.is_visible_in_tree(): continue
		var statement := program.statement(str(id))
		if statement.is_empty() or statement.kind != "value" or statement.expr.k != "call": continue
		_check_call(view, statement.expr, control, problems, placeholders)
	return {"problems": problems, "placeholders": placeholders}


func _check_call(view: OpenUIView, call: Dictionary, control: Control, problems: Array[String], placeholders: Dictionary) -> void:
	var type_name := str(call.name)
	if str(control.get_meta("openui_type", "")) != type_name or view.library.routes_slots(type_name): return
	var host := view.library.content_host(control, type_name)
	var visible: Array[Control] = []
	for child in host.get_children():
		if child is Control and (child as Control).visible and (child.has_meta("openui_managed") or child.has_meta(OpenUIPlaceholder.META)):
			if not child.is_queued_for_deletion(): visible.append(child)
	var props: Dictionary = control.get_meta("openui_props", {})
	var params: Array = view._program.library.components[type_name].params
	var at := 0
	for i in mini(call.args.size(), params.size()):
		var arg: Dictionary = call.args[i]
		if arg.k != "array": continue
		var kept: Variant = props.get(str(params[i].name))
		if not kept is Array: kept = []
		var holds_children := str(params[i].name) == "children" or (kept as Array).any(func(v: Variant) -> bool: return v is Dictionary and v.has("type"))
		if not holds_children: continue
		var cursor := 0
		for entry in arg.values:
			if entry.k != "ref" and entry.k != "call": continue
			var name := str(entry.get("n", entry.get("name", "")))
			var item: Variant = kept[cursor] if cursor < kept.size() else null
			var done: bool = item is Dictionary and item.has("type") and (
				str(item.get("statementId", "")) == name if entry.k == "ref" else str(item.type) == name)
			var node: Control = visible[at] if at < visible.size() else null
			if node == null:
				problems.append("%s: nothing in the slot of %s (%s)" % [type_name, name, "rendered" if done else "pending"])
				return
			if done:
				cursor += 1
				if node.has_meta(OpenUIPlaceholder.META):
					problems.append("%s: placeholder where %s already rendered" % [type_name, name])
					return
				if entry.k == "call": _check_call(view, entry, node, problems, placeholders)
			elif not node.has_meta(OpenUIPlaceholder.META):
				problems.append("%s: gap, %s has no placeholder" % [type_name, name])
				return
			elif (node as OpenUIPlaceholder).ref_name != name:
				problems.append("%s: placeholder for %s stands where %s belongs" % [type_name, (node as OpenUIPlaceholder).ref_name, name])
				return
			else:
				if not placeholders.has(name): placeholders[name] = []
				placeholders[name].append(node)
				if node.custom_minimum_size.y <= 0.0: problems.append("placeholder for %s has no height" % name)
			at += 1


# --- world ------------------------------------------------------------------------------------

func _check_world(path: String) -> void:
	var source := FileAccess.get_file_as_string(path)
	var stage := Node3D.new()
	root.add_child(stage)
	var view := OpenUIWorldView.new()
	view.theme_switcher_enabled = false
	stage.add_child(view)
	for anchor_name in ["table", "enemy_floor", "dice_tray", "scenery", "card_row", "counter", "loot_spot", "hand"]:
		var marker := Marker3D.new()
		marker.name = anchor_name
		stage.add_child(marker)
		view.register_anchor(anchor_name, marker)
	var shown := 0
	var label := path.get_file()
	for i in source.length():
		view.push(source[i])
		shown = maxi(shown, view.placeholder_count())
		for problem in _world_problems(view): failures.append("%s @%d: %s" % [label, i, problem])
	if shown == 0: failures.append(label + ": no world placeholder was ever shown")
	view.end_stream()
	await process_frame
	if view.placeholder_count() != 0: failures.append(label + ": world placeholders left after end_stream()")
	print("%s: %d pushes, up to %d world placeholders at once" % [label, source.length(), shown])
	stage.queue_free()
	await process_frame


## Every part still waiting for its statement has a ghost over it, and every child a rendered part
## references but has not got yet has a token; nothing else has a ghost.
func _world_problems(view: OpenUIWorldView) -> Array[String]:
	var problems: Array[String] = []
	var ghosts := view.placeholder_nodes()
	var expected := {}
	var program: OpenUIProgram = view._program
	for id in view.last_result.get("statements", []):
		var part := view.statement_node(str(id))
		if part != null and not part.visible:
			expected["part|" + str(id)] = true
			var ghost: Variant = ghosts.get("part|" + str(id))
			if ghost == null: problems.append("hidden part %s has no ghost" % id)
			else:
				# the ghost stands under the part's meshes (a speech bubble floats above its speaker)
				var bounds := OpenUIWorldPlaceholder.bounds_of(part)
				var foot := bounds.get_center() - Vector3(0, bounds.size.y * 0.5, 0)
				if (ghost as Node3D).global_position.distance_to(foot) > 0.05:
					problems.append("ghost of %s stands %.2f m from it" % [id, (ghost as Node3D).global_position.distance_to(foot)])
		if part == null or not part.visible: continue
		var statement := program.statement(str(id))
		if statement.is_empty() or statement.kind != "value" or statement.expr.k != "call": continue
		var props: Dictionary = part.get_meta("openui_props", {})
		var params: Array = program.library.components[str(statement.expr.name)].params
		for i in mini(statement.expr.args.size(), params.size()):
			var arg: Dictionary = statement.expr.args[i]
			if arg.k != "array": continue
			var kept: Variant = props.get(str(params[i].name))
			var ids := {}
			if kept is Array:
				for item in kept: if item is Dictionary: ids[str(item.get("statementId", ""))] = true
			for j in arg.values.size():
				var entry: Dictionary = arg.values[j]
				if entry.k == "ref" and not ids.has(str(entry.n)) and program.statement(str(entry.n)).get("kind", "value") == "value":
					var slot := "%s|%d|%d" % [id, i, j]
					expected[slot] = true
					if not ghosts.has(slot): problems.append("%s references %s, no token holds its place" % [id, entry.n])
	for slot in ghosts:
		if not expected.has(slot): problems.append("ghost %s has nothing to hold" % slot)
	return problems
