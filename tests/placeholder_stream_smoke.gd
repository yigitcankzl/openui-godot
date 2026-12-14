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

## Default-library components with several child slots or item lists: Form (buttons + fields),
## Tabs/Accordion items and their content, Steps, Carousel slides, card items' header/body/footer.
const MULTI_SLOT := "res://examples/playground/samples/trip_planner_slots.oui"

const WORLD_FIXTURES := [
	"res://addons/openui_world/recordings/smoke_world.oui",
	"res://examples/adventure/recordings/beat-2.oui",
]

## Worlds with an in-game Window: its children are standard UI controls, held by placeholders too.
const WINDOW_FIXTURES := [
	"res://examples/adventure/recordings/window-shop.oui",
	"res://examples/adventure/recordings/window-character.oui",
]

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_panel("intelligent_ui dashboard", "", DASHBOARD, true)
	await _check_panel("default library showcase", "default",
		FileAccess.get_file_as_string("res://examples/default_library/showcase.oui"), false)
	await _check_panel("default library multi-slot", "default", FileAccess.get_file_as_string(MULTI_SLOT), false)
	for path in WORLD_FIXTURES: await _check_world(path)
	for path in WINDOW_FIXTURES: await _check_world(path)
	if failures.is_empty():
		print("placeholder_stream_smoke: OK")
		quit(0)
	else:
		for failure in failures.slice(0, 20): print("FAIL " + failure)
		var per_label := {}
		for failure in failures: per_label[failure.get_slice(" @", 0).get_slice(":", 0)] = int(per_label.get(failure.get_slice(" @", 0).get_slice(":", 0), 0)) + 1
		print("failures per fixture: ", per_label)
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


func _check_call(view: OpenUIView, call: Dictionary, control: Control, problems: Array[String], placeholders: Dictionary, program: OpenUIProgram = null) -> void:
	if program == null: program = view._program
	var type_name := str(call.name)
	if str(control.get_meta("openui_type", "")) != type_name: return
	# Components with several slots (Form, Carousel, card items) route each child to its own host.
	var routed := view.library.routes_slots(type_name)
	var content := view.library.content_host(control, type_name)
	var hosts := {} # host instance id -> [visible children, next index]
	var props: Dictionary = control.get_meta("openui_props", {})
	var params: Array = program.library.components[type_name].params
	for i in mini(call.args.size(), params.size()):
		var kept: Variant = props.get(str(params[i].name))
		var schema: Dictionary = params[i].get("schema", {})
		var items: Variant = schema.get("items", {}) if schema.get("type") == "array" else schema
		while items is Dictionary and items.get("type") == "array": items = items.get("items", {})
		var slot: bool = items is Dictionary and (program.library.is_component_slot(items) or str(items.get("$ref", "")).ends_with("/Node") \
			or (items.get("type") == "object" and (items.get("properties", {}) as Dictionary).values().any(func(p: Variant) -> bool: return p is Dictionary and program.library.is_component_slot(p))))
		var holds_children: bool = slot or str(params[i].name) == "children" or (kept is Array and (kept as Array).any(func(v: Variant) -> bool: return v is Dictionary and v.has("type")))
		if not holds_children: continue
		var entries: Array = []
		_entries(call.args[i], kept, str(params[i].name), entries)
		for pair in entries:
			var entry: Dictionary = pair[0]
			var item: Variant = pair[1]
			var name := str(entry.get("n", entry.get("name", "")))
			var arrived: bool = item is Dictionary and item.has("type") and (
				str(item.get("statementId", "")) == name if entry.k == "ref" else str(item.type) == name)
			var host := content
			if routed: host = view.library.slot_host(control, type_name, str(pair[2]), content)
			if not hosts.has(host.get_instance_id()):
				var visible: Array[Control] = []
				for child in host.get_children():
					if child is Control and (child as Control).visible and (child.has_meta("openui_managed") or child.has_meta(OpenUIPlaceholder.META)):
						if not child.is_queued_for_deletion(): visible.append(child)
				hosts[host.get_instance_id()] = [visible, 0]
			var at: Array = hosts[host.get_instance_id()]
			var shown := arrived
			if arrived and entry.k == "ref":
				var target := view.statement_node(name)
				shown = target != null and target.visible
			var node: Control = at[0][at[1]] if at[1] < at[0].size() else null
			if node == null:
				problems.append("%s: nothing in the slot of %s (%s)" % [type_name, name, "rendered" if shown else "pending"])
				return
			if shown:
				if node.has_meta(OpenUIPlaceholder.META):
					problems.append("%s: placeholder where %s already rendered" % [type_name, name])
					return
				if entry.k == "call": _check_call(view, entry, node, problems, placeholders, program)
			elif not node.has_meta(OpenUIPlaceholder.META):
				problems.append("%s.%s: gap, %s has no placeholder" % [type_name, params[i].name, name])
				return
			elif (node as OpenUIPlaceholder).ref_name != name:
				problems.append("%s: placeholder for %s stands where %s belongs" % [type_name, (node as OpenUIPlaceholder).ref_name, name])
				return
			else:
				if not placeholders.has(name): placeholders[name] = []
				placeholders[name].append(node)
				if node.custom_minimum_size.y <= 0.0: problems.append("placeholder for %s has no height" % name)
			at[1] += 1


## [entry, evaluated item, prop path] for each reference or component call in `ast`, through nested
## lists and objects. Lists drop references that have not arrived, so indexes follow `value`.
func _entries(ast: Dictionary, value: Variant, path: String, out: Array) -> void:
	if ast.k == "array":
		var kept: Array = value if value is Array else []
		var cursor := 0
		for entry in ast.values:
			var item: Variant = kept[cursor] if cursor < kept.size() else null
			if entry.k == "array" or entry.k == "object":
				_entries(entry, item, "%s/%d" % [path, cursor], out)
				cursor += 1
			elif entry.k == "ref" or (entry.k == "call" and not OpenUIParser.BUILTINS.has(str(entry.name)) and not OpenUIFunctions.all().has(str(entry.name))):
				var name := str(entry.get("n", entry.get("name", "")))
				if entry.k == "ref" and item != null and not (item is Dictionary and item.has("type")):
					cursor += 1 # a plain value the host renders itself
					continue
				var here: bool = item is Dictionary and item.has("type") and (str(item.get("statementId", "")) == name if entry.k == "ref" else str(item.type) == name)
				out.append([entry, item if here else null, "%s/%d" % [path, cursor]])
				if here: cursor += 1
			else: cursor += 1
	elif ast.k == "object":
		for key in ast.values: _entries(ast.values[key], value.get(key) if value is Dictionary else null, "%s/%s" % [path, key], out)
	elif ast.k == "ref" or ast.k == "call":
		out.append([ast, value, path])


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
	var window_shown := 0
	for i in source.length():
		view.push(source[i])
		shown = maxi(shown, view.placeholder_count())
		for problem in _world_problems(view): failures.append("%s @%d: %s" % [label, i, problem])
		var window := _window_problems(view)
		window_shown = maxi(window_shown, window.shown)
		for problem in window.problems: failures.append("%s @%d: window %s" % [label, i, problem])
	if WINDOW_FIXTURES.has(path) and window_shown == 0: failures.append(label + ": no placeholder was ever shown in the window")
	if shown == 0: failures.append(label + ": no world placeholder was ever shown")
	view.end_stream()
	await process_frame
	if view.placeholder_count() != 0: failures.append(label + ": world placeholders left after end_stream()")
	for window in _windows(view):
		if window.body.placeholder_count() != 0: failures.append(label + ": window placeholders left after end_stream()")
	print("%s: %d pushes, up to %d world placeholders at once, up to %d in a window" % [label, source.length(), shown, window_shown])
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
		if part.has_method("owns_children"): continue # a Window's children are UI controls: _window_problems()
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


func _windows(view: OpenUIWorldView) -> Array[Node]:
	var result: Array[Node] = []
	for id in view.last_result.get("statements", []):
		var part := view.statement_node(str(id))
		if part != null and part.has_method("owns_children"): result.append(part)
	return result


## A shown Window's body lists its children in the statement's order: rendered children whose line
## has completed, and a placeholder for each one not written or not complete yet.
func _window_problems(view: OpenUIWorldView) -> Dictionary:
	var problems: Array[String] = []
	var shown := 0
	for window in _windows(view):
		if not window.visible: continue
		var body: OpenUIView = window.body
		var call: Dictionary = window.call("_children_call")
		var mounted := body.statement_node(body._root_key) if body._nodes.has(body._root_key) else null
		if call.is_empty() or mounted == null: continue
		shown = maxi(shown, body.placeholder_count())
		var placeholders := {}
		_check_call(body, call, mounted, problems, placeholders, view._program)
		# nested statements inside the window's children
		for id in body._nodes:
			var statement := view._program.statement(str(id))
			var control := body.statement_node(str(id))
			if statement.is_empty() or statement.kind != "value" or statement.expr.k != "call" or control == null or not control.is_visible_in_tree(): continue
			_check_call(body, statement.expr, control, problems, placeholders, view._program)
	return {"problems": problems, "shown": shown}
