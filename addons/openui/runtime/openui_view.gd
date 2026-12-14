class_name OpenUIView
extends Control

signal action(event: Dictionary)
signal tool_call(name: String, args: Dictionary, callback: Callable)
signal stream_finished
signal unknown_component(name: String, props: Dictionary)
## Emitted for every raw model/replay delta before it is parsed.
signal chunk_pushed(text: String)
## Emitted once when a streamed statement reaches a complete newline.
signal statement_completed(id: String)
## Emitted when a whole program is installed without chunk streaming.
signal source_changed(text: String)
signal component_feedback(kind: String)

@export var library: OpenUIComponentRegistry
## Picks a bundled component library by name: "intelligent_ui" (the default when unset), "default"
## (OpenUI's standard react-ui library: Stack, Tabs, Callout, charts, forms, card blocks, ...) or "game".
## Setting it replaces `library`; set it before the first program for a clean tree.
@export_enum("intelligent_ui", "default", "game") var library_preset: String:
	get: return _library_preset
	set(value):
		_library_preset = value
		library = OpenUIComponentRegistry.named(value)
		if is_node_ready(): _apply_theme_preset()
@export var reveal_pacing := true
## While streaming, a child the answer references but has not defined yet is held by a sized shimmer
## (OpenUIPlaceholder) in its slot; the real node replaces it in place. end_stream() clears them.
@export var stream_placeholders := true
@export var reduced_motion := false
## Animates nodes added, changed, or removed by apply_patch().
@export var animate_changes := false
## Wraps the content in a vertical ScrollContainer so tall output scrolls instead of being clipped.
@export var scroll_overflow := false
@export_enum("default_dark", "parchment", "tavern_board", "tavern_shop") var theme_preset: String:
	get: return _theme_preset
	set(value):
		_theme_preset = value if ["parchment", "tavern_board", "tavern_shop"].has(value) else "default_dark"
		if is_node_ready(): _apply_theme_preset()

var last_result: Dictionary = {}
## When set, button and kit action plans go to this Callable (plan, label) instead of running here.
## A host that owns the program (the world view's Window part) mounts trees with mount_tree() and
## routes their actions back to itself.
var action_handler: Callable
var _mounted_root: Variant = null

var _theme_preset := "default_dark"
var _library_preset := ""
var _source := ""
var _program: OpenUIProgram
var _stream: OpenUIStreamParser
var _streaming := false
var _mount: VBoxContainer
var _nodes: Dictionary = {}
var _types: Dictionary = {}
var _tools: Dictionary = {}
var _state_defaults: Dictionary = {}
var _page_fields: Dictionary = {}
var _form_fields: Dictionary = {}
var _query_args: Dictionary = {}
var _query_tokens: Dictionary = {}
var _query_timers: Dictionary = {}
var _unknown_reported: Dictionary = {}
var _reconciling := false
var _animating_patch := false
var _emitted_completed: Dictionary = {}
# Incremental reconcile bookkeeping. A node whose component data is the very same Dictionary as last time
# (the evaluator reuses cached statement values) and its whole subtree are skipped.
var _applied: Dictionary = {}     # key -> component data last applied to that node
var _kids: Dictionary = {}        # key -> child keys, in order
var _child_lists: Dictionary = {} # key -> [prop name, the single flat component array its children came from]
var _paths: Dictionary = {}       # key -> tree path
var _hidden: Dictionary = {}      # keys no longer in the tree (freed by the next final reconcile)
var _tree_valid := false          # bookkeeping above describes the current tree
var _root_key := ""
var _abort_incremental := false
var _placeholders: Dictionary = {} # slot key -> OpenUIPlaceholder, live only while streaming
var _mounted_program: OpenUIProgram # set_mounted_source()
var _mounted_call: Dictionary = {}
var _settled := {} # statement id -> [expr, props] whose last placeholder walk found every slot filled
## Number of component nodes visited by the last reconcile (diagnostics, tests, benchmarks).
var reconciled_count := 0


func _ready() -> void:
	_ensure_ready()


func _ensure_ready() -> void:
	if _mount != null: return
	if not get_parent() is Container: set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ensure_library()
	set_theme_preset(theme_preset)
	_mount = VBoxContainer.new()
	_mount.name = "OpenUIContent"
	_mount.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mount.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if scroll_overflow:
		var scroll := ScrollContainer.new()
		scroll.name = "OpenUIScroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(scroll)
		scroll.add_child(_mount)
	else:
		add_child(_mount)


func push(chunk: String) -> Dictionary:
	_ensure_ready()
	if not _streaming:
		var previous_state := _program.state.duplicate(true) if _program != null else {}
		_stream = OpenUIStreamParser.new(library.spec, library.functions, true)
		_stream.program().state = previous_state
		_settled.clear()
		_source = ""
		_streaming = true
		_emitted_completed.clear()
		source_changed.emit(_source)
	_source += chunk
	chunk_pushed.emit(chunk)
	last_result = _stream.push(chunk)
	_program = _stream.program()
	_stash_placeholders()
	_reconcile(last_result.get("root"))
	_sync_placeholders()
	_emit_completed(_stream.take_new_completed_ids())
	return last_result


func end_stream() -> Dictionary:
	_ensure_ready()
	if _stream == null:
		set_program(_source)
		return last_result
	last_result = _stream.end()
	_program = _stream.program()
	_streaming = false
	_clear_placeholders()
	_capture_defaults()
	_reconcile(last_result.get("root"), true)
	_sync_queries()
	_emit_completed(last_result.get("statements", []))
	stream_finished.emit()
	return last_result


func set_program(text: String) -> Dictionary:
	_ensure_ready()
	var previous_state := _program.state.duplicate(true) if _program != null else {}
	_source = text
	_stream = null
	_streaming = false
	_program = OpenUIProgram.new(library.spec, library.functions, true)
	_program.state = previous_state
	_clear_placeholders()
	last_result = _program.parse(_source)
	_capture_defaults()
	_reconcile(last_result.get("root"), true)
	_sync_queries()
	source_changed.emit(_source)
	_emit_completed(last_result.get("statements", []))
	return last_result


func apply_patch(text: String) -> Dictionary:
	_ensure_ready()
	if _program == null: return set_program(text)
	var merged := _program.merge(_source, text)
	_source = str(merged.text)
	last_result = _program.parse(_source)
	last_result.statements = merged.statements
	_streaming = false
	_clear_placeholders()
	_animating_patch = animate_changes and not reduced_motion
	_reconcile(last_result.get("root"), true)
	_animating_patch = false
	_sync_queries()
	source_changed.emit(_source)
	_emit_completed(last_result.get("statements", []))
	return last_result


## Renders an already evaluated component tree (a value from another program, e.g. a world
## Window's children wrapped in a Col) with this view's incremental reconciler. streaming disables
## actions the same way push() does. No parsing, queries or state happen here.
func mount_tree(root_value: Variant, streaming := false) -> void:
	_ensure_ready()
	# leaving the stream re-applies every control, so buttons disabled while streaming come back
	var force := _streaming != streaming
	_streaming = streaming
	_mounted_root = root_value
	_stash_placeholders()
	_reconcile(root_value, true, force)
	_sync_placeholders()


## For a view fed by mount_tree() from a host that owns the program (a world Window renders its
## children here): the host's program, and the call whose children the mounted root lists, in source
## order. While streaming, each child that has not arrived (or that the host still hides) then holds
## its slot with a placeholder, as a statement's children do in a streamed panel. `{}` turns it off.
func set_mounted_source(program: OpenUIProgram, root_call: Dictionary) -> void:
	_mounted_program = program
	_mounted_call = root_call


## Re-places the streaming placeholders (after a host changed which children are visible).
func refresh_placeholders() -> void:
	_stash_placeholders()
	_sync_placeholders()


## Re-applies the library's OpenUITheme to every mounted control (after library.ui_theme changed).
func restyle() -> void:
	_ensure_library()
	theme = library.ui_theme.build()
	_reconcile(_mounted_root if _program == null else last_result.get("root"), true, true)
	_restyle_placeholders()


func _restyle_placeholders() -> void:
	for placeholder in _placeholders.values():
		if is_instance_valid(placeholder): (placeholder as OpenUIPlaceholder).ui_theme = library.ui_theme


func reset() -> void:
	_clear_placeholders()
	for timer in _query_timers.values():
		if is_instance_valid(timer): (timer as Timer).queue_free()
	for control in _nodes.values():
		if is_instance_valid(control): (control as Control).queue_free()
	_nodes.clear()
	_types.clear()
	_applied.clear()
	_kids.clear()
	_child_lists.clear()
	_paths.clear()
	_hidden.clear()
	_tree_valid = false
	_query_args.clear()
	_query_tokens.clear()
	_query_timers.clear()
	_page_fields.clear()
	_form_fields.clear()
	_state_defaults.clear()
	_unknown_reported.clear()
	_source = ""
	last_result.clear()
	_stream = null
	_program = null
	_streaming = false
	_emitted_completed.clear()


func _emit_completed(ids: Array) -> void:
	for raw_id in ids:
		var id := str(raw_id)
		if id.is_empty() or _emitted_completed.has(id): continue
		_emitted_completed[id] = true
		statement_completed.emit(id)


## Re-runs every Query so the UI follows host state changes without a model call.
func refresh_queries() -> void:
	if _program == null or _streaming: return
	for query in _program.runtime_calls("query"): _fetch_query(query, true)


func register_tool(name: String, implementation: Callable) -> void:
	_tools[name] = implementation
	_query_args.clear()
	_sync_queries()


func statement_node(statement_id: String) -> Control:
	return _nodes.get(statement_id) as Control


func rendered_node_count() -> int:
	return _nodes.size()


func state_snapshot() -> Dictionary:
	return _program.state.duplicate(true) if _program != null else {}


func program_text() -> String:
	return _source


func set_theme_preset(preset_name: String) -> void:
	_theme_preset = preset_name if ["parchment", "tavern_board", "tavern_shop"].has(preset_name) else "default_dark"
	_apply_theme_preset()


func _apply_theme_preset() -> void:
	_ensure_library()
	library.ui_theme = OpenUITheme.preset(_theme_preset)
	theme = library.ui_theme.build()
	if _program != null: _reconcile(last_result.get("root"), true, true)
	_restyle_placeholders()


func _ensure_library() -> void:
	if library == null:
		library = OpenUIComponentRegistry.from_file("res://addons/openui/library/intelligent_ui.spec.json")


func _capture_defaults() -> void:
	if _state_defaults.is_empty() and _program != null: _state_defaults = _program.state.duplicate(true)


func _reconcile(root_value: Variant, final := false, force := false) -> void:
	_reconciling = true
	reconciled_count = 0
	if force: _applied.clear()
	var done := false
	if _tree_valid and not force and root_value is Dictionary and _root_key == _key_of(root_value, "root"):
		_abort_incremental = false
		_reconcile_component(root_value, _mount, "root", "", {}, 0, true)
		done = not _abort_incremental
	if not done: _reconcile_full(root_value)
	if final:
		for key in _hidden.keys():
			# Variant, not Control: a freed node cannot be cast.
			var old: Variant = _nodes.get(key)
			_nodes.erase(key)
			_types.erase(key)
			_applied.erase(key)
			_kids.erase(key)
			_child_lists.erase(key)
			_paths.erase(key)
			if is_instance_valid(old):
				if _animating_patch: _animate_removed(old as Control)
				else: (old as Control).queue_free()
		_hidden.clear()
	_reconciling = false


func _key_of(data: Dictionary, fallback: String) -> String:
	var statement_id := str(data.get("statementId", ""))
	return statement_id if not statement_id.is_empty() else fallback


## Old-style pass over the whole tree: hides everything, re-shows what is reachable, rebuilds the bookkeeping.
func _reconcile_full(root_value: Variant) -> void:
	for control in _nodes.values():
		if is_instance_valid(control): (control as Control).visible = false
	var seen := {}
	_abort_incremental = false
	_hidden.clear() # everything is hidden already; re-shown nodes must not wake their old descendants
	if root_value is Dictionary:
		_root_key = _key_of(root_value, "root")
		_reconcile_component(root_value, _mount, "root", "", seen, 0, false)
	else:
		_root_key = ""
	_hidden.clear()
	for key in _nodes:
		if not seen.has(key): _hidden[key] = true
	_tree_valid = true


func _reconcile_component(data: Dictionary, parent: Control, path: String, form_name: String, seen: Dictionary, order: int, incremental: bool) -> String:
	var type_name := str(data.get("type", ""))
	if type_name.is_empty(): return ""
	var statement_id := str(data.get("statementId", ""))
	var key := statement_id if not statement_id.is_empty() and not seen.has(statement_id) else path
	# A node kept in a skipped subtree owns its key; seeing the same key at another path means the
	# first-occurrence assignment may have changed, which only a full walk resolves.
	if incremental and _nodes.has(key) and _paths.get(key) != path:
		_abort_incremental = true
		return key
	seen[key] = true
	reconciled_count += 1
	var control := _nodes.get(key) as Control
	var existed: bool = control != null and is_instance_valid(control) and _types.get(key) == type_name
	if control == null or not is_instance_valid(control) or _types.get(key) != type_name:
		if control != null and is_instance_valid(control):
			if _animating_patch: _animate_removed(control)
			else:
				control.visible = false
				control.queue_free()
		control = library.create_component(type_name)
		control.set_meta("openui_managed", true)
		_nodes[key] = control
		_types[key] = type_name
		_applied.erase(key)
		parent.add_child(control)
		_connect_control(control, type_name)
		if not library.has_renderer(type_name) and not _unknown_reported.has(type_name):
			_unknown_reported[type_name] = true
			unknown_component.emit(type_name, data.get("props", {}))
		if _animating_patch: _animate_added.call_deferred(control)
		else: _reveal(control)
	elif control.get_parent() != parent:
		control.reparent(parent)
	_paths[key] = path
	_place(control, parent, order)
	if _hidden.has(key): _show_subtree(key)
	control.visible = true
	var props: Dictionary = data.get("props", {})
	if existed and is_same(_applied.get(key), data):
		# Same evaluated value as last pass: nothing to update. A full walk still has to visit the children.
		if not incremental:
			var unchanged_form := str(props.name) if type_name == "Form" and props.has("name") else form_name
			_reconcile_children(key, props, library.content_host(control, type_name), path, unchanged_form, seen, false, control, type_name)
		return key
	_applied[key] = data
	control.set_meta("openui_key", key)
	control.set_meta("openui_type", type_name)
	control.set_meta("openui_statement_id", statement_id)
	control.set_meta("openui_form_name", form_name)
	var changed: bool = existed and control.get_meta("openui_props", {}) != props
	control.set_meta("openui_props", props)
	var display_props := _resolve_bindings(props)
	library.update_component(control, type_name, display_props)
	if _animating_patch and changed: _animate_changed.call_deferred(control)
	_set_streaming_disabled(control, type_name, display_props)
	var next_form := str(props.name) if type_name == "Form" and props.has("name") else form_name
	var content := library.content_host(control, type_name)
	_reconcile_children(key, props, content, path, next_form, seen, incremental, control, type_name)
	return key


func _reconcile_children(key: String, props: Dictionary, content: Control, path: String, form_name: String, seen: Dictionary, incremental: bool, control: Control = null, type_name := "") -> void:
	var old_kids: Array = _kids.get(key, [])
	var new_kids: Array[String] = []
	# A component with several slots (a Form's fields and buttons, a table column's cells) places each
	# child in the host its library returns for the child's prop path; order counts per host.
	var routed := control != null and library.routes_slots(type_name)
	var list_name := "" if routed else _component_list_prop(props)
	var fast := not list_name.is_empty()
	var list: Array = props[list_name] if fast else []
	var shared_prefix := 0
	if fast:
		# Common case (Col/Row/Card children): one flat array of components. Entries that are the same
		# Dictionary as last time keep their node and subtree; only the changed tail is visited.
		var previous: Array = []
		if incremental and _child_lists.has(key) and _child_lists[key][0] == list_name: previous = _child_lists[key][1]
		var limit := mini(mini(previous.size(), list.size()), old_kids.size())
		while shared_prefix < limit and is_same(previous[shared_prefix], list[shared_prefix]): shared_prefix += 1
		for i in range(shared_prefix, list.size()):
			var item: Variant = list[i]
			if not item is Dictionary or not item.has("type") or not item.has("props"):
				fast = false
				break
	if fast:
		new_kids.assign(old_kids.slice(0, shared_prefix))
		for i in range(shared_prefix, list.size()):
			var child_key := _reconcile_component(list[i], content, "%s/%s/%d" % [path, list_name, i], form_name, seen, i, incremental)
			if _abort_incremental: return
			new_kids.append(child_key)
		_child_lists[key] = [list_name, list]
	else:
		_child_lists.erase(key)
		var children: Array[Dictionary] = []
		_collect_components(props, path, children)
		var per_host := {}
		for i in children.size():
			var host := content
			var order := i
			if routed:
				host = library.slot_host(control, type_name, str(children[i].path).substr(path.length() + 1), content)
				order = int(per_host.get(host.get_instance_id(), 0))
				per_host[host.get_instance_id()] = order + 1
			var child_key := _reconcile_component(children[i].value, host, children[i].path, form_name, seen, order, incremental)
			if _abort_incremental: return
			new_kids.append(child_key)
	if incremental and not old_kids.is_empty(): # a full walk rebuilds _hidden from what it saw
		var kept := {}
		for child_key in new_kids: kept[child_key] = true
		for child_key in old_kids:
			if not kept.has(child_key): _hide_subtree(child_key, seen)
	_kids[key] = new_kids


## Name of the only prop that can hold components when it is a non-empty Array and every other prop is
## a scalar; "" otherwise. Items are validated by the caller.
func _component_list_prop(props: Dictionary) -> String:
	var found := ""
	for name in props:
		var value: Variant = props[name]
		if value is Dictionary: return ""
		if value is Array:
			if not found.is_empty(): return ""
			found = name
	if found.is_empty() or props[found].is_empty(): return ""
	return found


func _hide_subtree(key: String, seen: Dictionary) -> void:
	# A path-derived key may be reused by a node of the new tree; whatever this pass visited stays.
	if _hidden.has(key) or seen.has(key): return
	_hidden[key] = true
	var control := _nodes.get(key) as Control
	if control != null and is_instance_valid(control): control.visible = false
	for child_key in _kids.get(key, []): _hide_subtree(child_key, seen)


func _show_subtree(key: String) -> void:
	if not _hidden.has(key): return
	_hidden.erase(key)
	var control := _nodes.get(key) as Control
	if control != null and is_instance_valid(control): control.visible = true
	for child_key in _kids.get(key, []): _show_subtree(child_key)


func _collect_components(value: Variant, path: String, out: Array[Dictionary]) -> void:
	if value is Dictionary and value.has("type") and value.has("props"):
		out.append({"value": value, "path": path})
		return
	if value is Array:
		for i in value.size(): _collect_components(value[i], "%s/%d" % [path, i], out)
	elif value is Dictionary:
		for key in value: _collect_components(value[key], "%s/%s" % [path, key], out)


func _resolve_bindings(value: Variant) -> Variant:
	if value is Dictionary:
		# Child components are reconciled as nodes of their own; do not copy their subtrees.
		if value.has("type") and value.has("props"): return value
		if value.has("$binding"): return _program.state.get(str(value["$binding"])) if _program != null else null
		var result := {}
		for key in value: result[key] = _resolve_bindings(value[key])
		return result
	if value is Array:
		if not value.is_empty() and value[0] is Dictionary and value[0].has("type") and value[0].has("props"): return value
		var result: Array = []
		for item in value: result.append(_resolve_bindings(item))
		return result
	return value


func _place(control: Control, parent: Control, order: int) -> void:
	var base := 0
	var count := parent.get_child_count()
	while base < count and not parent.get_child(base).has_meta("openui_managed"): base += 1
	var index := mini(base + order, count - 1)
	if control.get_parent() == parent and control.get_index() == index: return
	parent.move_child(control, index)


func _connect_control(control: Control, type_name: String) -> void:
	if control.has_signal("feedback"): control.feedback.connect(func(kind: String) -> void: component_feedback.emit(kind))
	# Game Kit controls: `bound_value` writes the component's $binding, `run_action` runs an action plan.
	if control.has_signal("bound_value"): control.bound_value.connect(_on_bound_value.bind(control))
	if control.has_signal("run_action"): control.run_action.connect(_on_plan.bind(control))
	# Controls that report through bound_value/run_action only (the default library's inputs) skip the
	# type-name wiring below, which assumes the Intelligent UI control of the same name.
	if control.has_meta("openui_self_wired"): return
	if type_name == "Button" or type_name == "IconButton" or type_name == "Pressable":
		(control as Button).pressed.connect(_on_button.bind(control))
	elif type_name == "QuestCard" or type_name == "ItemSlot":
		control.activated.connect(_on_button.bind(control))
	elif type_name == "Link":
		(control as LinkButton).pressed.connect(_on_link.bind(control))
	elif type_name == "Input":
		(OpenUIInputComponents.field(control) as LineEdit).text_changed.connect(_on_text_changed.bind(control))
	elif type_name == "TextArea":
		(OpenUIInputComponents.field(control) as TextEdit).text_changed.connect(_on_text_area_changed.bind(control))
	elif type_name == "Select":
		(OpenUIInputComponents.field(control) as OptionButton).item_selected.connect(_on_item_selected.bind(control))
	elif type_name == "Checkbox":
		(control as CheckBox).toggled.connect(_on_value_changed.bind(control))
	elif type_name == "ColorField":
		(OpenUIInputComponents.field(control) as ColorPickerButton).color_changed.connect(_on_color_changed.bind(control))
	elif type_name == "Slider":
		(OpenUIInputComponents.field(control) as HSlider).value_changed.connect(_on_value_changed.bind(control))
	elif ["SegmentedControl", "RadioGroup", "DatePicker", "Timer"].has(type_name):
		control.value_changed.connect(_on_advanced_value_changed.bind(control, type_name))


func _on_advanced_value_changed(value: Variant, control: Control, type_name: String) -> void:
	if not _reconciling: _write_input(control, value, type_name.to_snake_case())


func _set_streaming_disabled(control: Control, type_name: String, props: Dictionary) -> void:
	if control.has_method("set_actions_disabled"):
		control.call("set_actions_disabled", _streaming)
		if control.has_meta("openui_self_wired"): return
	if control is BaseButton: (control as BaseButton).disabled = _streaming or bool(props.get("disabled", false))
	if type_name == "Input": (OpenUIInputComponents.field(control) as LineEdit).editable = not _streaming
	elif type_name == "TextArea": (OpenUIInputComponents.field(control) as TextEdit).editable = not _streaming
	elif type_name == "Select": (OpenUIInputComponents.field(control) as OptionButton).disabled = _streaming
	elif type_name == "Slider": (OpenUIInputComponents.field(control) as HSlider).editable = not _streaming


func _reveal(control: Control) -> void:
	if not reveal_pacing or reduced_motion or not is_inside_tree(): return
	control.modulate.a = 0.0
	var tween := control.create_tween()
	tween.tween_property(control, "modulate:a", 1.0, 0.12)


## Number of pending-reference placeholders on screen (tests, diagnostics).
func placeholder_count() -> int:
	return _placeholders.size()


## Placeholders sit between managed children only after _sync_placeholders(); the reconciler's
## _place() indexes managed children from the first one, so they wait at the end of their host.
func _stash_placeholders() -> void:
	for placeholder in _placeholders.values():
		if is_instance_valid(placeholder) and placeholder.get_parent() != null:
			var host: Node = placeholder.get_parent()
			host.move_child(placeholder, host.get_child_count() - 1)


func _clear_placeholders() -> void:
	for placeholder in _placeholders.values(): _drop_placeholder(placeholder)
	_placeholders.clear()


## Detaches at once (the real node takes the index in the same frame) and frees.
func _drop_placeholder(placeholder: Variant) -> void:
	if not is_instance_valid(placeholder): return
	var node := placeholder as Node
	if node.get_parent() != null: node.get_parent().remove_child(node)
	node.queue_free()


## Walks every rendered statement's own expression: an entry of a component-children argument that
## references a statement not defined yet gets a placeholder in the slot the child will take.
func _sync_placeholders() -> void:
	var wanted := {}
	var program := _program if _program != null else _mounted_program
	if stream_placeholders and _streaming and program != null:
		if _program == null and not _mounted_call.is_empty():
			var mounted: Variant = _nodes.get(_root_key)
			if mounted != null and is_instance_valid(mounted):
				_placeholders_for(program, _mounted_call, mounted as Control, "mounted", wanted)
		for key in _nodes:
			if _hidden.has(key): continue
			var control: Variant = _nodes[key]
			if not is_instance_valid(control) or not (control as Control).visible: continue
			var statement := program.statement(str(key))
			if statement.is_empty() or statement.get("kind") != "value": continue
			# A statement whose slots were all filled stays filled while its expression and props are the
			# same instances, so only new or changed statements are walked again.
			var props: Variant = (control as Control).get_meta("openui_props", null)
			var settled: Variant = _settled.get(key)
			if settled != null and is_same(settled[0], statement.expr) and is_same(settled[1], props): continue
			var before := wanted.size()
			_placeholders_for(program, statement.expr, control as Control, str(key), wanted)
			if wanted.size() == before: _settled[key] = [statement.expr, props]
			else: _settled.erase(key)
	for slot in _placeholders.keys():
		if wanted.has(slot): continue
		_drop_placeholder(_placeholders[slot])
		_placeholders.erase(slot)


func _placeholders_for(program: OpenUIProgram, call: Dictionary, control: Control, slot_prefix: String, wanted: Dictionary) -> void:
	if call.get("k") != "call": return
	var type_name := str(call.name)
	var definition: Variant = program.library.components.get(type_name)
	if definition == null or str(control.get_meta("openui_type", "")) != type_name: return
	var content := library.content_host(control, type_name)
	# Components with several slots (a Form's fields and buttons, a Carousel's slides, a card item's
	# header, body and footer) put each child in the host the library returns for its prop path, in
	# order per host, as _reconcile_children() does.
	var routed := library.routes_slots(type_name)
	var props: Dictionary = control.get_meta("openui_props", {})
	var params: Array = definition.params
	var hosts := {} # host instance id -> {managed, present, after}: managed children accounted for so far
	for i in mini(call.args.size(), params.size()):
		var evaluated: Variant = props.get(str(params[i].name))
		if not _is_child_param(program, params[i], evaluated if evaluated is Array else ([evaluated] if evaluated is Dictionary else [])): continue
		var slots: Array[Dictionary] = []
		_slot_entries(program, call.args[i], evaluated, str(params[i].name), slots)
		for j in slots.size():
			var slot: Dictionary = slots[j]
			var host: Control = library.slot_host(control, type_name, slot.path, content) if routed else content
			var at: Dictionary = hosts.get(host.get_instance_id(), {})
			if at.is_empty():
				at = {"managed": _managed_children(host), "present": 0, "after": null}
				hosts[host.get_instance_id()] = at
			var managed: Array[Control] = at.managed
			if slot.count >= 0:
				# Each(...), a ternary, a literal, a plain value: whatever it evaluated to is already in place
				at.present += slot.count
				if slot.count > 0 and at.present - 1 < managed.size(): at.after = managed[at.present - 1]
				continue
			var entry: Dictionary = slot.entry
			# A statement its host still hides (a world Window shows each child once its line completes)
			# is not on screen yet either.
			if not slot.arrived or (entry.k == "ref" and not _shown(str(entry.n))):
				# a reference not defined yet, or a statement (or inline call) still too short to render
				var key := "%s|%d|%d" % [slot_prefix, i, j]
				wanted[key] = true
				at.after = _place_placeholder(key, host, at.after, str(entry.get("n", entry.get("name", ""))), _is_horizontal(host))
				continue
			var child: Control = managed[at.present] if at.present < managed.size() else null
			at.present += 1
			if child == null: continue
			at.after = child
			if entry.k == "call": _placeholders_for(program, entry, child, "%s|%d|%d" % [slot_prefix, i, j], wanted)


## Flattens one argument into its child entries in source order, each with the relative prop path its
## node takes ("fields/0", "children/1/0", "footer/price") and whether it arrived in `value`, what the
## evaluator kept (references not defined yet are dropped from arrays, so indexes follow `value`).
## An entry that is not a reference or component call gets `count`: how many components it holds.
func _slot_entries(program: OpenUIProgram, ast: Dictionary, value: Variant, path: String, out: Array[Dictionary]) -> void:
	match ast.get("k"):
		"array":
			var kept: Array = value if value is Array else []
			var cursor := 0
			for entry in ast.values:
				var item: Variant = kept[cursor] if cursor < kept.size() else null
				var at_path := "%s/%d" % [path, cursor]
				if entry.k == "array" or entry.k == "object":
					cursor += 1
					_slot_entries(program, entry, item, at_path, out)
				elif _is_child_entry(program, entry):
					var arrived := _arrived(entry, item)
					if arrived: cursor += 1
					elif entry.k == "ref" and item != null and not _is_component(item) and not program.statement(str(entry.n)).is_empty():
						cursor += 1 # a plain value (text, number) the host renders itself
						out.append({"count": 0, "path": at_path})
						continue
					out.append({"entry": entry, "arrived": arrived, "count": -1, "path": at_path})
				elif cursor < kept.size():
					cursor += 1
					out.append({"count": _component_count(item), "path": at_path})
		"object":
			var fields: Dictionary = value if value is Dictionary and not _is_component(value) else {}
			for key in ast.values:
				_slot_entries(program, ast.values[key], fields.get(key), "%s/%s" % [path, key], out)
		_:
			if _is_child_entry(program, ast):
				if ast.k == "ref" and value != null and not _is_component(value) and not program.statement(str(ast.n)).is_empty():
					out.append({"count": 0, "path": path})
				else:
					out.append({"entry": ast, "arrived": _arrived(ast, value), "count": -1, "path": path})
			else:
				out.append({"count": _component_count(value), "path": path})


func _is_child_entry(program: OpenUIProgram, entry: Dictionary) -> bool:
	if entry.k == "ref": return true
	var name := str(entry.get("name", ""))
	return entry.k == "call" and not OpenUIParser.BUILTINS.has(name) and not program.library.functions.has(name)


static func _is_component(value: Variant) -> bool:
	return value is Dictionary and value.has("type") and value.has("props")


static func _arrived(entry: Dictionary, item: Variant) -> bool:
	if not _is_component(item): return false
	return str(item.get("statementId", "")) == str(entry.n) if entry.k == "ref" else str(item.type) == str(entry.name)


static func _component_count(value: Variant) -> int:
	if _is_component(value): return 1
	var count := 0
	if value is Array:
		for item in value: count += _component_count(item)
	return count


func _shown(statement_id: String) -> bool:
	var node: Variant = _nodes.get(statement_id)
	return node != null and is_instance_valid(node) and (node as Control).visible


static func _is_horizontal(host: Control) -> bool:
	return host is HBoxContainer or host is GridContainer or host is HFlowContainer \
		or (host is OpenUIFlexContainer and not (host as OpenUIFlexContainer).vertical)


## A parameter holds child components when its schema says so (Node / component refs, or an
## untyped `children`), or when what it evaluated to already holds a component.
func _is_child_param(program: OpenUIProgram, param: Dictionary, kept: Array) -> bool:
	var schema: Dictionary = param.get("schema", {})
	var items: Variant = schema.get("items", {}) if schema.get("type") == "array" else schema
	while items is Dictionary and items.get("type") == "array": items = items.get("items", {}) # Carousel slides
	if items is Dictionary:
		if program.library.is_component_slot(items) or str(items.get("$ref", "")).ends_with("/Node"): return true
		if items.is_empty() and str(param.name) == "children": return true
		# an object of component slots (a card item's footer: {price, button})
		if items.get("type") == "object":
			for property in (items.get("properties", {}) as Dictionary).values():
				if property is Dictionary and program.library.is_component_slot(property): return true
	for item in kept:
		if item is Dictionary and item.has("type") and item.has("props"): return true
	return false


func _managed_children(host: Control) -> Array[Control]:
	var result: Array[Control] = []
	for child in host.get_children():
		if child.has_meta("openui_managed") and (child as Control).visible: result.append(child as Control)
	return result


## Puts the placeholder for `slot` right after `after` (or before the host's first managed child)
## and returns it, so the next pending entry lines up behind it.
func _place_placeholder(slot: String, host: Control, after: Control, reference: String, horizontal: bool) -> Control:
	var placeholder := _placeholders.get(slot) as OpenUIPlaceholder
	if placeholder == null or not is_instance_valid(placeholder):
		placeholder = OpenUIPlaceholder.new()
		_placeholders[slot] = placeholder
		host.add_child(placeholder)
	elif placeholder.get_parent() != host:
		placeholder.reparent(host, false)
	placeholder.configure(reference, library.ui_theme, horizontal, reveal_pacing and not reduced_motion)
	var target := 0
	if after != null and after.get_parent() == host:
		target = after.get_index() + 1
	else:
		while target < host.get_child_count() and not host.get_child(target).has_meta("openui_managed") \
				and not host.get_child(target).has_meta(OpenUIPlaceholder.META):
			target += 1
	if placeholder.get_index() < target: target -= 1
	if placeholder.get_index() != target: host.move_child(placeholder, target)
	return placeholder


func _animate_added(control: Control) -> void:
	if not is_instance_valid(control) or not control.is_inside_tree(): return
	var target := control.position
	control.position.y += 10.0
	control.modulate.a = 0.0
	var tween := control.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "position", target, 0.2)
	tween.tween_property(control, "modulate:a", 1.0, 0.16)


func _animate_changed(control: Control) -> void:
	if not is_instance_valid(control) or not control.is_inside_tree(): return
	control.modulate = Color("ffe29a")
	control.create_tween().tween_property(control, "modulate", Color.WHITE, 0.28)


func _animate_removed(control: Control) -> void:
	if control.has_method("release"): control.call("release")
	control.visible = true
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.pivot_offset = control.size * 0.5
	var tween := control.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(control, "scale", Vector2(0.88, 0.88), 0.16)
	tween.tween_property(control, "modulate:a", 0.0, 0.16)
	tween.chain().tween_callback(control.queue_free)


func _on_button(control: Control) -> void:
	if _streaming: return
	if not _form_valid(control): return
	var props: Dictionary = control.get_meta("openui_props", {})
	var plan: Variant = props.get("action")
	# the default library's IconButton names itself with `name` (its accessible and action label)
	var label := str(props.get("label", props.get("name", "")))
	var form_name := str(control.get_meta("openui_form_name", ""))
	if action_handler.is_valid():
		action_handler.call(plan, label)
	elif plan is Dictionary and plan.has("actions"):
		_run_actions(plan.actions, 0, label, form_name)
	else:
		_emit_assistant(label, null, false, form_name)


func _on_bound_value(value: Variant, control: Control) -> void:
	if _streaming: return
	# Hover can fire while a re-layout shows controls under a still mouse; apply it right after.
	if _reconciling: _on_bound_value.call_deferred(value, control)
	elif is_instance_valid(control): _write_input(control, value, str(control.get_meta("openui_component_type", "game")))


func _on_plan(plan: Variant, label: String, control: Control) -> void:
	if _streaming: return
	var form_name := str(control.get_meta("openui_form_name", ""))
	if action_handler.is_valid(): action_handler.call(plan, label)
	elif plan is Dictionary and plan.has("actions"): _run_actions(plan.actions, 0, label, form_name)
	else: _emit_assistant(label, null, false, form_name)


func _on_link(control: Control) -> void:
	var url := str(control.get_meta("openui_url", ""))
	if not url.is_empty(): _emit_event("open_url", "", {"url": url}, str(control.get_meta("openui_form_name", "")))


func _run_actions(steps: Array, index: int, label: String, form_name: String) -> void:
	if index >= steps.size(): return
	var step: Dictionary = steps[index]
	var name := str(step.get("action", ""))
	var args: Array = step.get("args", [])
	match name:
		"Set":
			if args.size() >= 2 and _program != null:
				_program.state[str(args[0])] = args[1]
				_rerender()
		"Reset":
			if _program != null:
				for target in args: _program.state[str(target)] = _state_defaults.get(str(target))
				_rerender()
		"Run":
			if not args.is_empty():
				var id := str(args[0])
				var mutation := _find_call("mutation", id)
				if not mutation.is_empty():
					if not _start_mutation(mutation, _run_actions.bind(steps, index + 1, label, form_name)): return
					return
				var query := _find_call("query", id)
				if not query.is_empty(): _fetch_query(query, true)
		"ToAssistant": _emit_assistant(str(args[0]) if not args.is_empty() else label, args[1] if args.size() > 1 else null, args.size() > 1, form_name)
		"OpenUrl": _emit_event("open_url", "", {"url": str(args[0]) if not args.is_empty() else ""}, form_name)
		_:
			var params := {}
			var names := library.action_param_names(name)
			for i in mini(names.size(), args.size()): params[names[i]] = args[i]
			_emit_event(name, "", params, form_name)
	_run_actions(steps, index + 1, label, form_name)


func _emit_assistant(message: String, context: Variant, has_context: bool, form_name: String) -> void:
	var params := {}
	if has_context: params.context = context
	_emit_event("continue_conversation", message, params, form_name)


func _emit_event(type_name: String, message: String, params: Dictionary, form_name: String) -> void:
	action.emit({
		"type": type_name,
		"params": params,
		"humanFriendlyMessage": message,
		"formName": form_name if not form_name.is_empty() else null,
		"formState": _form_payload(form_name),
	})


func _form_payload(form_name: String) -> Dictionary:
	if not form_name.is_empty(): return {form_name: _form_fields.get(form_name, {}).duplicate(true)}
	var result := _program.state.duplicate(true) if _program != null else {}
	result.merge(_page_fields, true)
	return result


func _on_text_changed(value: String, control: Control) -> void:
	if not _reconciling: _write_input(control, value, "input")


func _on_text_area_changed(control: Control) -> void:
	if not _reconciling: _write_input(control, (OpenUIInputComponents.field(control) as TextEdit).text, "textarea")


func _on_item_selected(index: int, control: Control) -> void:
	if _reconciling: return
	var select := OpenUIInputComponents.field(control) as OptionButton
	_write_input(control, select.get_item_metadata(index), "select")


func _on_color_changed(value: Color, control: Control) -> void:
	if not _reconciling: _write_input(control, "#" + value.to_html(false), "colorfield")


func _on_value_changed(value: Variant, control: Control) -> void:
	if not _reconciling: _write_input(control, value, "checkbox" if control is CheckBox else "slider")


func _write_input(control: Control, value: Variant, component_type: String) -> void:
	var props: Dictionary = control.get_meta("openui_props", {})
	if str(props.get("type", "")) == "number":
		value = null if str(value).is_empty() else float(value)
	var binding := ""
	for prop_value in props.values():
		if prop_value is Dictionary and prop_value.has("$binding"):
			binding = str(prop_value["$binding"])
			break
	if not binding.is_empty() and _program != null:
		_program.state[binding] = value
	else:
		var name := str(props.get("name", control.get_meta("openui_statement_id", "field")))
		var wrapped := {"value": value, "componentType": component_type}
		var form_name := str(control.get_meta("openui_form_name", ""))
		if form_name.is_empty(): _page_fields[name] = wrapped
		else:
			if not _form_fields.has(form_name): _form_fields[form_name] = {}
			_form_fields[form_name][name] = wrapped
	_rerender()


func _form_valid(control: Control) -> bool:
	var form: Control
	var current := control.get_parent()
	while current is Control:
		if str(current.get_meta("openui_type", "")) == "Form":
			form = current
			break
		current = current.get_parent()
	if form == null: return true
	var valid := true
	for candidate in form.find_children("*", "Control", true, false):
		var props: Dictionary = candidate.get_meta("openui_props", {})
		var rules: Variant = props.get("rules")
		if not rules is Dictionary or rules.is_empty(): continue
		var value: Variant = null
		for prop_value in props.values():
			if prop_value is Dictionary and prop_value.has("$binding"):
				value = _program.state.get(str(prop_value["$binding"]))
				break
		if value == null:
			var field_name := str(props.get("name", candidate.get_meta("openui_statement_id", "")))
			var form_name := str(candidate.get_meta("openui_form_name", ""))
			var fields: Dictionary = _page_fields if form_name.is_empty() else _form_fields.get(form_name, {})
			value = fields.get(field_name, {}).get("value")
		# Controls that can show a message (the default library's fields) get every failure at once.
		if candidate.has_method("show_validation"):
			var failed := OpenUIValidation.first_failure(value, rules)
			candidate.call("show_validation", failed, rules)
			if not failed.is_empty(): valid = false
		elif not OpenUIValidation.is_valid(value, rules): return false
	return valid


func _rerender() -> void:
	if _program == null: return
	last_result = _program.reevaluate()
	_reconcile(last_result.get("root"), true)
	_sync_queries()


func _sync_queries() -> void:
	if _program == null or _streaming: return
	var live := {}
	for query in _program.runtime_calls("query"):
		var id := str(query.statementId)
		live[id] = true
		if not _query_args.has(id) or _query_args[id] != query.args:
			_fetch_query(query)
		_update_query_timer(query)
	for id in _query_timers.keys().duplicate():
		if live.has(id): continue
		(_query_timers[id] as Timer).queue_free()
		_query_timers.erase(id)


func _fetch_query(query: Dictionary, force := false) -> void:
	var id := str(query.statementId)
	if not force and _query_args.get(id) == query.args: return
	_query_args[id] = query.args.duplicate(true) if query.args is Dictionary or query.args is Array else query.args
	var token := int(_query_tokens.get(id, 0)) + 1
	_query_tokens[id] = token
	_call_tool(str(query.tool), query.args if query.args is Dictionary else {}, _query_done.bind(id, token))


func _query_done(value: Variant, id: String, token: int) -> void:
	if _program == null or _query_tokens.get(id) != token: return
	_program.runtime_values[id] = value
	_rerender()


func _update_query_timer(query: Dictionary) -> void:
	var id := str(query.statementId)
	var seconds := float(query.refresh)
	if seconds <= 0.0:
		if _query_timers.has(id):
			(_query_timers[id] as Timer).queue_free()
			_query_timers.erase(id)
		return
	var timer := _query_timers.get(id) as Timer
	if timer == null:
		timer = Timer.new()
		timer.name = "QueryRefresh_" + id.validate_node_name()
		timer.timeout.connect(_refresh_query.bind(id))
		add_child(timer)
		_query_timers[id] = timer
	timer.wait_time = maxf(seconds, 0.05)
	timer.start()


func _refresh_query(id: String) -> void:
	var query := _find_call("query", id)
	if not query.is_empty(): _fetch_query(query, true)


func _find_call(kind: String, id: String) -> Dictionary:
	if _program == null: return {}
	for call in _program.runtime_calls(kind):
		if call.statementId == id: return call
	return {}


func _start_mutation(mutation: Dictionary, continuation: Callable) -> bool:
	var id := str(mutation.statementId)
	var tool_name := str(mutation.tool)
	if not _tool_available(tool_name): return false
	_program.runtime_values[id] = {"status": "loading", "data": null, "error": null}
	_call_tool(tool_name, mutation.args if mutation.args is Dictionary else {}, _mutation_done.bind(id, continuation))
	return true


func _mutation_done(value: Variant, id: String, continuation: Callable) -> void:
	if _program == null: return
	_program.runtime_values[id] = {"status": "success", "data": value, "error": null}
	_rerender()
	continuation.call()


func _tool_available(name: String) -> bool:
	return _tools.has(name) or not get_signal_connection_list("tool_call").is_empty()


func _call_tool(name: String, args: Dictionary, callback: Callable) -> bool:
	if not _tool_available(name): return false
	var called := [false]
	var once := func(value: Variant) -> void:
		if called[0]: return
		called[0] = true
		callback.call(value)
	tool_call.emit(name, args, once)
	if _tools.has(name) and not called[0]:
		var implementation: Callable = _tools[name]
		var value: Variant = implementation.call(args)
		if value is Signal: (value as Signal).connect(once, CONNECT_ONE_SHOT)
		else: once.call(value)
	return true
